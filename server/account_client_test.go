package main

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/hex"
	"encoding/pem"
	"errors"
	"fmt"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

// Each run trusts exactly one temporary root. The signing and server
// keys stay in process memory. No certificate is installed on the machine.
func accountCertificate(t *testing.T) (tls.Certificate, []byte) {
	t.Helper()
	key := func() *ecdsa.PrivateKey {
		k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
		if err != nil {
			t.Fatal(err)
		}
		return k
	}
	rootKey, leafKey := key(), key()
	now := time.Now()
	ca := &x509.Certificate{
		SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: "Bellwater disposable test root"},
		NotBefore: now.Add(-time.Minute), NotAfter: now.Add(time.Hour),
		IsCA: true, BasicConstraintsValid: true, MaxPathLenZero: true,
		KeyUsage: x509.KeyUsageCertSign,
	}
	leaf := &x509.Certificate{
		SerialNumber: big.NewInt(2), Subject: pkix.Name{CommonName: "bellwater.test"},
		DNSNames: []string{"bellwater.test"}, IPAddresses: []net.IP{net.IPv4(127, 0, 0, 1)},
		NotBefore: ca.NotBefore, NotAfter: ca.NotAfter,
		KeyUsage: x509.KeyUsageDigitalSignature, ExtKeyUsage: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
	}
	rootDER, err := x509.CreateCertificate(rand.Reader, ca, ca, &rootKey.PublicKey, rootKey)
	if err != nil {
		t.Fatal(err)
	}
	leafDER, err := x509.CreateCertificate(rand.Reader, leaf, ca, &leafKey.PublicKey, rootKey)
	if err != nil {
		t.Fatal(err)
	}
	return tls.Certificate{Certificate: [][]byte{leafDER}, PrivateKey: leafKey},
		pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: rootDER})
}

func testAccountEndpoint(t *testing.T) (string, []byte) {
	t.Helper()
	return accountEndpointAt(t, filepath.Join(t.TempDir(), "accounts.db"))
}

func accountEndpointAt(t *testing.T, path string) (string, []byte) {
	t.Helper()
	cert, ca := accountCertificate(t)
	db, h, err := openAccountVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	ts := httptest.NewUnstartedServer(h)
	addr, ok := ts.Listener.Addr().(*net.TCPAddr)
	if !ok || !addr.IP.Equal(net.IPv4(127, 0, 0, 1)) {
		ts.Listener.Close()
		db.Close()
		t.Fatal("account QA requires IPv4 loopback")
	}
	ts.TLS = &tls.Config{MinVersion: tls.VersionTLS12, Certificates: []tls.Certificate{cert}}
	ts.StartTLS()
	return liveTestWorld(t, db, h, ts), ca
}

func TestAccountOneRunTrust(t *testing.T) {
	url, anchor := testAccountEndpoint(t)
	if !strings.HasPrefix(url, "wss://127.0.0.1:") {
		t.Fatal("expected WSS on loopback")
	}
	_, other := accountCertificate(t)
	for _, tc := range []struct {
		label, host string
		root        []byte
		valid       bool
	}{
		{"other root", "", other, false},
		{"wrong host", "unrelated.test", anchor, false},
		{"verified IP", "", anchor, true},
		{"verified DNS", "bellwater.test", anchor, true},
	} {
		t.Run(tc.label, func(t *testing.T) {
			pool := x509.NewCertPool()
			if !pool.AppendCertsFromPEM(tc.root) {
				t.Fatal("invalid authority")
			}
			tr := &http.Transport{TLSClientConfig: &tls.Config{RootCAs: pool, ServerName: tc.host, MinVersion: tls.VersionTLS12}}
			defer tr.CloseIdleConnections()
			ctx, cancel := context.WithTimeout(t.Context(), 4*time.Second)
			defer cancel()
			c, _, err := websocket.Dial(ctx, url, &websocket.DialOptions{HTTPClient: &http.Client{Transport: tr}})
			if err != nil {
				var invalidCertificate *tls.CertificateVerificationError
				if tc.valid || !errors.As(err, &invalidCertificate) {
					t.Fatal(err)
				}
				return
			}
			defer c.CloseNow()
			if !tc.valid {
				t.Fatal("untrusted endpoint accepted")
			}
			client{t, c}.checkAvailability(true)
		})
	}
}

func accountTestEnv(t *testing.T, dir string) []string {
	t.Helper()
	url, ca := testAccountEndpoint(t)
	path := filepath.Join(dir, "qa-ca.crt")
	if err := os.WriteFile(path, ca, 0600); err != nil {
		t.Fatal(err)
	}
	return []string{"BELLWATER_QA_CA=" + path, "BELLWATER_QA_WSS=" + url}
}

func TestAccountGodotTransport(t *testing.T) {
	bin := os.Getenv("GODOT_BIN")
	if bin == "" {
		t.Skip("set GODOT_BIN to run the TLS probe")
	}
	dir := t.TempDir()
	script, err := filepath.Abs("../tools/tests/tls_probe.gd")
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, bin, "--headless", "--path", dir, "--script", script, "--log-file", filepath.Join(dir, "probe.log"))
	cmd.Env = append(os.Environ(), accountTestEnv(t, dir)...)
	out, err := cmd.CombinedOutput()
	if err != nil || !bytes.Contains(out, []byte("PASS verified loopback availability")) || bytes.Contains(out, []byte("ERROR:")) {
		t.Fatalf("credential-free availability probe: %v\n%s", err, out)
	}
}

// The editor client receives only a URL and an ephemeral public root.
// The driver generates its own test secret, never read from arguments.
func TestAccountClientHarness(t *testing.T) {
	bin := os.Getenv("GODOT_BIN")
	if bin == "" || os.Getenv("BELLWATER_ACCOUNT_QA") != "1" {
		t.Skip("set GODOT_BIN and BELLWATER_ACCOUNT_QA=1")
	}
	dir := t.TempDir()
	project := filepath.Join(dir, "client")
	copyGodotProject(t, project)
	mode := "--headless"
	var extra []string
	capture := os.Getenv("BELLWATER_CAPTURE")
	if capture != "" {
		if !filepath.IsAbs(capture) || filepath.Ext(capture) != ".png" {
			t.Fatal("use a fresh absolute PNG path")
		}
		if _, err := os.Stat(strings.TrimSuffix(capture, ".png") + "-login.png"); !os.IsNotExist(err) {
			t.Fatal("choose a new screenshot name")
		}
		mode = "--windowed"
		extra = append(extra, "--screenshot="+capture)
	}
	// Start both processes before awaiting either. Keep command output
	// private, including on startup failure or a deadline.
	start := func(t *testing.T, profile, name, pass string, env []string, input string, args ...string) func() {
		t.Helper()
		ctx, cancel := context.WithTimeout(t.Context(), 100*time.Second)
		t.Cleanup(cancel)
		cmd := exec.CommandContext(ctx, bin, append([]string{"--path", project, "--audio-driver", "Dummy", "--log-file", filepath.Join(profile, name+".log")}, args...)...)
		cmd.Env = append(os.Environ(), "APPDATA="+profile, "LOCALAPPDATA="+profile, "XDG_DATA_HOME="+profile, "XDG_CONFIG_HOME="+profile)
		cmd.Env = append(cmd.Env, env...)
		if input != "" {
			cmd.Stdin = strings.NewReader(input + "\n")
		}
		var log bytes.Buffer
		cmd.Stdout, cmd.Stderr = &log, &log
		if err := cmd.Start(); err != nil {
			t.Fatal("client launch failed")
		}
		finished := false
		t.Cleanup(func() {
			if !finished {
				cancel()
				_ = cmd.Wait()
			}
		})
		return func() {
			t.Helper()
			err := cmd.Wait()
			finished = true
			cancel()
			out := log.Bytes()
			if input != "" && bytes.Contains(out, []byte(input)) {
				t.Fatal("generated input in client output")
			}
			// Never relay arbitrary client output during authentication.
			if err != nil || bytes.Contains(out, []byte("ERROR:")) || !bytes.Contains(out, []byte(pass)) {
				out = bytes.ReplaceAll(out, []byte("\r\n"), []byte("\n"))
				for i := 0; i <= 10; i++ {
					if bytes.Contains(out, []byte(fmt.Sprintf("QA_STAGE %d\n", i))) {
						t.Log("last account check", i)
					}
				}
				for _, flag := range []string{"SCRIPT ERROR", "Parse Error", "TLS handshake error", "Invalid access", "Invalid call", "resource still in use"} {
					if bytes.Contains(out, []byte(flag)) {
						t.Log("category", flag)
					}
				}
				t.Fatalf("%s did not complete cleanly (%v). Account output withheld.", name, err)
			}
			t.Log(name, "passed")
		}
	}
	start(t, dir, "import", "", nil, "", "--headless", "--import")()
	script, err := filepath.Abs("../tools/tests/account_loop.gd")
	if err != nil {
		t.Fatal(err)
	}
	args := []string{mode, "--resolution", "1600x900", "--script", script, "--"}
	t.Run("scenes", func(t *testing.T) {
		start(t, dir, "account client", "PASS authenticated account", accountTestEnv(t, dir), "", append(args, extra...)...)()
	})
	// Each subtest's cleanup stops the WSS village before the next
	// process starts. Keep only the account database across restarts.
	db := filepath.Join(t.TempDir(), "relocated.db")
	first, second := t.TempDir(), t.TempDir()
	generated := func() string {
		var raw [24]byte
		rand.Read(raw[:])
		return hex.EncodeToString(raw[:])
	}
	fern, pip := generated(), generated()
	type launch struct{ phase, profile, input string }
	for _, group := range [][]launch{
		{{"register", first, fern}},
		{{"resume", first, fern}},
		{{"fresh", first, pip}},
		{{"different-profile", second, fern}},
		{{"visit-fern", first, fern}, {"visit-pip", second, pip}},
		{{"return-fern", second, fern}},
		{{"return-pip", first, pip}},
	} {
		if !t.Run(group[0].phase, func(t *testing.T) {
			url, root := accountEndpointAt(t, db)
			ca := filepath.Join(t.TempDir(), "root.crt")
			if err := os.WriteFile(ca, root, 0600); err != nil {
				t.Fatal(err)
			}
			env := []string{"BELLWATER_QA_CA=" + ca, "BELLWATER_QA_WSS=" + url}
			var waits []func()
			for _, trial := range group {
				waits = append(waits, start(t, trial.profile, trial.phase, "PASS account launch", env, trial.input, "--headless", "--resolution", "1600x900", "--script", script, "--", "--qa-launch="+trial.phase))
			}
			for _, wait := range waits {
				wait()
			}
			for _, trial := range group {
				// Include Godot logs, settings, and all user:// files. Never
				// echo a matching path or content on failure.
				err := filepath.WalkDir(trial.profile, func(path string, d os.DirEntry, err error) error {
					if err != nil {
						return err
					}
					if strings.Contains(path, fern) || strings.Contains(path, pip) {
						return denied
					}
					if d.IsDir() {
						return nil
					}
					if !d.Type().IsRegular() {
						return denied
					}
					data, err := os.ReadFile(path)
					if err != nil || bytes.Contains(data, []byte(fern)) || bytes.Contains(data, []byte(pip)) {
						return denied
					}
					return nil
				})
				if err != nil {
					t.Fatal("could not verify clean client profile")
				}
			}
		}) {
			return
		}
	}
}
