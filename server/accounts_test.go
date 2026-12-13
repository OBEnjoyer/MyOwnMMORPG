package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	"github.com/coder/websocket"
	"github.com/coder/websocket/wsjson"
	bolt "go.etcd.io/bbolt"
)

func secureVillage(t *testing.T, path string) (func() client, func()) {
	t.Helper()
	db, h, err := openAccountVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	server := httptest.NewTLSServer(h)
	closeVillage := runVillage(t, db, h, server)
	return func() client {
		t.Helper()
		ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
		defer cancel()
		url := "wss" + strings.TrimPrefix(server.URL, "https") + "/ws"
		conn, _, err := websocket.Dial(ctx, url, &websocket.DialOptions{HTTPClient: server.Client()})
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { conn.CloseNow() })
		return client{t, conn}
	}, closeVillage
}

func (c client) checkAvailability(account bool) {
	c.t.Helper()
	c.send(`{"type":"availability"}`)
	ctx, cancel := context.WithTimeout(c.t.Context(), 2*time.Second)
	defer cancel()
	var got availability
	mode := "local"
	if account {
		mode = "account"
	}
	if err := wsjson.Read(ctx, c.conn, &got); err != nil {
		c.t.Fatal(err)
	}
	if got.Type != "availability" || got.Mode != mode || got.AuthAvailable != account ||
		len(got.Worlds) != 1 || got.Worlds[0] != (realm{"bellwater_1", "Bellwater 1"}) {
		c.t.Fatal("incorrect world or credential availability")
	}
}

func (c client) authenticate(op, name, secret string) response {
	c.t.Helper()
	c.checkAvailability(true)
	frame, err := json.Marshal(map[string]string{"type": op, "world": worldID, "username": name, "password": secret})
	if err != nil {
		c.t.Fatal(err)
	}
	c.send(string(frame))
	return c.until(func(r response) bool { return r.Type == "state" || r.Code == "auth" })
}

// Keep the original player reading during expensive password checks. At the
// accelerated test tick an unread stream can hit the slow-reader limit before
// the second handshake, leaving no active login for that attempt to race.
func (c client) whileOnline(name string, attempts func()) {
	c.t.Helper()
	ctx, cancel := context.WithTimeout(c.t.Context(), 6*time.Second)
	defer cancel()
	done := make(chan struct{})
	result := make(chan error, 1)
	go func() {
		for {
			var frame response
			if err := wsjson.Read(ctx, c.conn, &frame); err != nil {
				result <- err
				return
			}
			if frame.Type != "state" || frame.You != name {
				result <- errors.New("original character stream changed during login")
				return
			}
			select {
			case <-done:
				result <- nil
				return
			default:
			}
		}
	}()
	attempts()
	close(done)
	if err := <-result; err != nil {
		c.t.Fatalf("original login dropped: %v", err)
	}
}

func TestAccountProgressIsBoundAcrossRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "private.db")
	connect, shutdown := secureVillage(t, path)
	secret := " 水 " + rand.Text() + "  "
	a, b := connect(), connect()
	if b.authenticate("register", "Pip", secret).You != "Pip" {
		t.Fatal("second account registration")
	}
	b.conn.CloseNow()
	fresh := a.authenticate("register", "Fern", secret)
	if fresh.You != "Fern" || fresh.XP != (game.XP{}) || fresh.Inventory != (game.Inventory{}) {
		t.Fatal("new character was not fresh")
	}
	var duplicate, attempt response
	a.whileOnline("Fern", func() {
		duplicate = connect().authenticate("register", "fern", rand.Text())
		attempt = connect().authenticate("login", "Fern", secret)
	})
	if duplicate.Code != "auth" || duplicate.You != "" {
		t.Fatal("duplicate registration")
	}
	if attempt.Code != "auth" || attempt.Message != duplicate.Message || attempt.You != "" {
		t.Fatal("concurrent login accepted or disclosed account state")
	}
	a.send(`{"type":"accept","id":"frame"}`)
	a.until(func(r response) bool { return r.Quests[0].Status == "active" })
	a.send(`{"type":"gather","id":"t1"}`)
	a.until(func(r response) bool { return r.Inventory.Wood == 1 })
	a.send(`{"type":"gather","id":"r1"}`)
	a.until(func(r response) bool { return r.Inventory.Ore == 1 })
	a.send(`{"type":"complete","id":"frame"}`)
	complete := a.until(func(r response) bool { return r.Quests[0].Status == "complete" })
	if complete.XP.Woodcutting != 20 || complete.XP.Mining != 20 || complete.XP.Crafting != 10 {
		t.Fatal("incorrect practice or quest reward")
	}
	a.send(`{"type":"hello","name":"Pip"}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
	b = connect()
	other := b.authenticate("login", "Pip", secret)
	if other.You != "Pip" || len(other.Players) != 2 || other.Inventory != (game.Inventory{}) || other.XP != (game.XP{}) || other.Quests[0].Status != "available" {
		t.Fatal("other player's progress changed")
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	shutdown()
	raw, err := os.ReadFile(path)
	if err != nil || bytes.Contains(raw, []byte(secret)) {
		t.Fatal("could not confirm password absent from database")
	}
	if db, _, err := openVillage(path); err == nil {
		db.Close()
		t.Fatal("local mode opened a private village")
	}
	// Restore an offline copy in a separate directory. The original
	// stays closed until the restoration and replay checks have finished.
	t.Run("offline restore", func(t *testing.T) {
		backup := filepath.Join(t.TempDir(), "backup.db")
		if err := copyVillage(path, backup, nil); err == nil {
			t.Fatal("local copy command accepted an account village")
		}
		trusted := sha256.Sum256(raw)
		if err := copyVillage(path, backup, &trusted); err != nil {
			t.Fatal(err)
		}
		copyBytes, err := os.ReadFile(backup)
		if err != nil || !bytes.Equal(raw, copyBytes) {
			t.Fatal("offline copy mismatch")
		}
		recovered := filepath.Join(t.TempDir(), "restored.db")
		if err := copyVillage(backup, recovered, &trusted); err != nil {
			t.Fatal(err)
		}
		if db, _, err := openVillage(recovered); err == nil {
			db.Close()
			t.Fatal("restoring an account save permitted a local name join")
		}
		start, stop := secureVillage(t, recovered)
		if start().authenticate("login", "Fern", rand.Text()).Code != "auth" {
			t.Fatal("wrong password accepted after restore")
		}
		fern := start()
		state := fern.authenticate("login", "Fern", secret)
		if state.You != "Fern" || state.Inventory != complete.Inventory || state.XP != complete.XP || state.Players[0].Tile != complete.Players[0].Tile || state.Quests[0].Status != "complete" {
			t.Fatal("restored progress differed")
		}
		for _, kind := range []string{"accept", "complete"} {
			fern.send(`{"type":"` + kind + `","id":"frame"}`)
			fern.until(func(r response) bool { return r.Code == "invalid" })
		}
		if next := fern.until(func(r response) bool { return r.Type == "state" }); next.XP != complete.XP {
			t.Fatal("replayed restored quest")
		}
		pip := start()
		if newcomer := pip.authenticate("login", "Pip", secret); newcomer.You != "Pip" || newcomer.XP != (game.XP{}) || newcomer.Inventory != (game.Inventory{}) || newcomer.Quests[0].Status != "available" {
			t.Fatal("other account not isolated after restore")
		}
		fern.conn.CloseNow()
		pip.conn.CloseNow()
		stop()
		for _, original := range []string{path, backup} {
			if unchanged, err := os.ReadFile(original); err != nil || !bytes.Equal(unchanged, raw) {
				t.Fatal("original or backup changed")
			}
		}
	})
	connect, _ = secureVillage(t, path)
	for _, attempt := range []response{
		connect().authenticate("login", "Missing", secret),
		connect().authenticate("login", "Fern", rand.Text()),
	} {
		if attempt.Code != "auth" || attempt.Message != duplicate.Message || attempt.You != "" {
			t.Fatal("failed sign-in exposed account state")
		}
	}
	if connect().authenticate("login", "fern", strings.TrimSpace(secret)).Code != "auth" {
		t.Fatal("whitespace was discarded")
	}
	a = connect()
	restored := a.authenticate("login", "FERN", secret)
	if restored.You != "Fern" || restored.Inventory != complete.Inventory || restored.XP != complete.XP ||
		restored.Quests[0].Status != "complete" || restored.Players[0].Tile != complete.Players[0].Tile {
		t.Fatal("character did not survive a restart")
	}
	a.send(`{"type":"complete","id":"frame"}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
	if r := a.until(func(r response) bool { return r.Type == "state" }); r.XP != complete.XP || r.You != "Fern" {
		t.Fatal("replayed reward or changed character")
	}
}

func TestAccountModeIsolation(t *testing.T) {
	local := filepath.Join(t.TempDir(), "local.db")
	url, stop := village(t, local)
	p := dial(t, url)
	p.checkAvailability(false)
	if p.hello("Fern").You != "Fern" {
		t.Fatal("local hello no longer works")
	}
	p.conn.CloseNow()
	p = dial(t, url)
	p.send(`{"type":"login","username":"Fern","world":"bellwater_1"}`)
	p.until(func(r response) bool { return r.Code == "hello" })
	p.conn.CloseNow()
	stop()
	if s, _, err := openAccountVillage(local); err == nil {
		s.Close()
		t.Fatal("account service adopted a name-only save")
	}
	path := filepath.Join(t.TempDir(), "secure.db")
	s, h, err := openAccountVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest("GET", "http://127.0.0.1:8787/ws", nil))
	if rec.Code != http.StatusForbidden {
		t.Fatal("account hub accepted plaintext")
	}
	s.Close()
	connect, _ := secureVillage(t, path)
	for _, msg := range []string{
		`{"type":"hello","name":"Fern"}`,
		`{"type":"login","username":"Fern","username":"Pip"}`,
		`{"type":"availability","username":"Fern"}`,
		`{"type":"availability"}`,
	} {
		c := connect()
		c.checkAvailability(true)
		c.send(msg)
		c.until(func(r response) bool { return r.Code == "auth" })
	}
}

func TestAccountAtomicCreationSaltAndCorruption(t *testing.T) {
	path := filepath.Join(t.TempDir(), "secure.db")
	s, h, err := openAccountVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	a := h.accounts
	secret := rand.Text()
	request := func(name string) map[string]any {
		return map[string]any{"type": "register", "world": worldID, "username": name, "password": secret}
	}
	_, register, err := a.authorize(request("Fern"))
	if err != nil {
		t.Fatal(err)
	}
	if err := register(game.Save{Slots: map[string]game.Character{"fern": {Name: "Fern"}}}); err == nil {
		t.Fatal("invalid initial save was committed")
	}
	if err := s.View(func(tx *bolt.Tx) error {
		if tx.Bucket(identities).Get([]byte("fern")) != nil {
			return denied
		}
		return nil
	}); err != nil {
		t.Fatal("identity survived failed character write")
	}
	for _, name := range []string{"Fern", "Pip"} {
		_, create, err := a.authorize(request(name))
		if err != nil {
			t.Fatal(err)
		}
		k, err := h.world.JoinAccount(name, create)
		if err != nil {
			t.Fatal(err)
		}
		h.world.Leave(k)
	}
	if err := s.Update(func(tx *bolt.Tx) error {
		b := tx.Bucket(identities)
		x, y := b.Get([]byte("fern")), b.Get([]byte("pip"))
		if len(x) != len(verifier{}) || len(y) != len(verifier{}) ||
			bytes.Equal(x[1:1+saltLen], y[1:1+saltLen]) || bytes.Equal(x[1+saltLen:], y[1+saltLen:]) {
			return denied
		}
		return b.Delete([]byte("pip"))
	}); err != nil {
		t.Fatal("invalid salt or verifier")
	}
	s.Close()
	if db, _, err := openAccountVillage(path); err == nil {
		db.Close()
		t.Fatal("incomplete identity set was accepted")
	}
}

func TestAccountPolicyAndLimits(t *testing.T) {
	db, h, err := openAccountVillage(filepath.Join(t.TempDir(), "secure.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a := h.accounts
	form := map[string]any{"type": "register", "world": worldID, "username": "Fern", "password": rand.Text()}
	for _, bad := range []struct {
		key   string
		value any
	}{
		{"world", "unlisted"}, {"type", "hello"}, {"username", "_wrong"}, {"password", strings.Repeat("水", 14)},
		{"password", strings.Repeat("水", 129)}, {"password", false}, {"password", nil},
	} {
		was := form[bad.key]
		form[bad.key] = bad.value
		if _, _, err := a.authorize(form); err == nil {
			t.Fatal("accepted malformed account request")
		}
		form[bad.key] = was
	}
	form["slot"] = "Pip"
	if _, _, err := a.authorize(form); err == nil {
		t.Fatal("accepted slot override")
	}
	delete(form, "slot")
	form["password"] = strings.Repeat("水", 128)
	if _, _, err := a.authorize(form); err != nil {
		t.Fatal("rejected 128 Unicode characters")
	}
	for range cap(a.workers) {
		a.workers <- struct{}{}
	}
	if _, _, err := a.authorize(form); err == nil {
		t.Fatal("hash capacity exceeded")
	}
	for range cap(a.workers) {
		<-a.workers
	}
	now := time.Now().Add(2 * time.Minute)
	for range 12 {
		if !a.allow(now) {
			t.Fatal("unexpected throttle")
		}
	}
	if a.allow(now.Add(59*time.Second)) || !a.allow(now.Add(time.Minute)) {
		t.Fatal("attempt window")
	}
}
