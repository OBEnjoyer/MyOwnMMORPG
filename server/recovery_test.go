package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base32"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func issueFor(name, secret string) map[string]any {
	return map[string]any{"type": "issue_recovery", "world": worldID, "username": name, "password": secret}
}

func recoverFor(name, code, secret string) map[string]any {
	return map[string]any{"type": "recover", "world": worldID, "username": name, "code": code, "new_password": secret}
}

// Do not print generated secrets, even on unexpected frames.
func (c client) recoveryCode(request map[string]any, success bool) string {
	c.t.Helper()
	c.checkAvailability(true)
	raw, err := json.Marshal(request)
	if err != nil {
		c.t.Fatal("recovery request")
	}
	c.send(string(raw))
	ctx, cancel := context.WithTimeout(c.t.Context(), 3*time.Second)
	defer cancel()
	_, frame, err := c.conn.Read(ctx)
	var reply map[string]string
	if err != nil || json.Unmarshal(frame, &reply) != nil {
		c.t.Fatal("missing recovery response")
	}
	if _, _, err = c.conn.Read(ctx); err == nil || ctx.Err() != nil {
		c.t.Fatal("account maintenance should end the socket immediately")
	}
	if !success {
		if len(reply) != 3 || reply["type"] != "error" || reply["code"] != "auth" || reply["message"] != "Could not enter Bellwater 1. Check your details and try again." {
			c.t.Fatal("unexpected recovery success or non-generic error")
		}
		return ""
	}
	code := reply["code"]
	decoded, err := base32.StdEncoding.DecodeString(code)
	if len(reply) != 2 || reply["type"] != "recovery" || err != nil || len(decoded) != 20 {
		c.t.Fatal("expected a single new recovery code")
	}
	return code
}

func TestAccountRecoveryOverWSS(t *testing.T) {
	path := filepath.Join(t.TempDir(), "private.db")
	start, next, other := rand.Text(), rand.Text(), rand.Text()
	connect, stop := secureVillage(t, path)
	pip, fern := connect(), connect()
	if pip.authenticate("register", "Pip", other).You != "Pip" || fern.authenticate("register", "Fern", start).You != "Fern" {
		t.Fatal("registration")
	}
	pip.conn.CloseNow()
	connect().recoveryCode(issueFor("Fern", start), false)
	fern.send(`{"type":"accept","id":"frame"}`)
	fern.until(func(r response) bool { return r.Quests[0].Status == "active" })
	fern.send(`{"type":"gather","id":"t1"}`)
	fern.until(func(r response) bool { return r.Inventory.Wood == 1 })
	fern.send(`{"type":"gather","id":"r1"}`)
	fern.until(func(r response) bool { return r.Inventory.Ore == 1 })
	fern.send(`{"type":"complete","id":"frame"}`)
	done := fern.until(func(r response) bool { return r.Quests[0].Status == "complete" })
	fern.conn.CloseNow()
	stop()

	connect, stop = secureVillage(t, path)
	connect().recoveryCode(issueFor("Fern", rand.Text()), false)
	connect().recoveryCode(recoverFor("Fern", base32.StdEncoding.EncodeToString(make([]byte, 20)), next), false)
	old := connect().recoveryCode(issueFor("Fern", start), true)
	code := connect().recoveryCode(issueFor("FERN", start), true)
	if old == code {
		t.Fatal("issue must rotate the code")
	}
	extra := recoverFor("Fern", code, next)
	extra["slot"] = "Pip"
	connect().recoveryCode(extra, false)
	wrongWorld := recoverFor("Fern", code, next)
	wrongWorld["world"] = "other"
	connect().recoveryCode(wrongWorld, false)
	connect().recoveryCode(recoverFor("Fern", code, code), false)
	connect().recoveryCode(recoverFor("Fern", old, next), false)
	connect().recoveryCode(recoverFor("Pip", code, next), false)
	connect().recoveryCode(recoverFor("Missing", code, next), false)
	connect().recoveryCode(recoverFor("Fern", code, rand.Text()[:12]), false)
	connect().recoveryCode(recoverFor("Fern", code, start), false)
	stop()

	// Keep the last known checkpoint independently of the backup.
	before := sha256.Sum256(readCopy(t, path))
	stale := filepath.Join(t.TempDir(), "before.db")
	if err := copyVillage(path, stale, &before); err != nil {
		t.Fatal(err)
	}

	connect, stop = secureVillage(t, path)
	fresh := connect().recoveryCode(recoverFor("fErN", code, next), true)
	if fresh == code || fresh == old {
		t.Fatal("code reused")
	}
	connect().recoveryCode(recoverFor("Fern", code, rand.Text()), false)
	if connect().authenticate("login", "Fern", start).Code != "auth" {
		t.Fatal("old password survived")
	}
	stop()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	for _, v := range []string{start, next, other, old, code, fresh} {
		if bytes.Contains(data, []byte(v)) {
			t.Fatal("plaintext secret stored")
		}
	}

	// The original password and spent code are both valid in the old
	// backup. A structurally valid older village cannot be trusted here.
	current := sha256.Sum256(data)
	dir := t.TempDir()
	restored := filepath.Join(dir, "restored.db")
	for _, digest := range []*[sha256.Size]byte{nil, {}, &current} {
		if err := copyVillage(stale, restored, digest); err == nil {
			t.Fatal("accepted pre-reset account backup")
		}
		if files, err := os.ReadDir(dir); err != nil || len(files) != 0 {
			t.Fatal("rejected restore left a file behind")
		}
	}
	if err := copyVillage(path, restored, &current); err != nil {
		t.Fatal(err)
	}
	connect, stop = secureVillage(t, restored)
	connect().recoveryCode(recoverFor("Fern", code, rand.Text()), false)
	if connect().authenticate("login", "Fern", start).Code != "auth" {
		t.Fatal("restored an obsolete password")
	}
	fern = connect()
	resumed := fern.authenticate("login", "Fern", next)
	if resumed.You != "Fern" || resumed.Inventory != done.Inventory || resumed.XP != done.XP || resumed.Quests[0].Status != "complete" {
		t.Fatal("account recovery altered progress")
	}
	fern.send(`{"type":"complete","id":"frame"}`)
	fern.until(func(r response) bool { return r.Type == "error" })
	if s := fern.until(func(r response) bool { return r.Type == "state" }); s.XP != done.XP {
		t.Fatal("second claim")
	}
	connect().recoveryCode(recoverFor("Fern", fresh, rand.Text()), false)
	pip = connect()
	if s := pip.authenticate("login", "Pip", other); s.You != "Pip" || s.Inventory != (game.Inventory{}) || s.XP != (game.XP{}) {
		t.Fatal("unrelated account changed")
	}
	fern.conn.CloseNow()
	pip.conn.CloseNow()
	stop()

	connect, stop = secureVillage(t, restored)
	final := rand.Text()
	connect().recoveryCode(recoverFor("Fern", fresh, final), true)
	fern = connect()
	if s := fern.authenticate("login", "Fern", final); s.You != "Fern" || s.XP != done.XP {
		t.Fatal("replacement code did not survive restart")
	}
	fern.conn.CloseNow()
	stop()
}

func TestAccountRecoveryIsolationAndCorruption(t *testing.T) {
	// Local development sockets have no maintenance commands. Use only
	// empty commands here, never send any credentials over plaintext.
	url, stop := village(t, filepath.Join(t.TempDir(), "local.db"))
	for _, frame := range []string{`{"type":"recover"}`, `{"type":"issue_recovery"}`} {
		c := dial(t, url)
		c.checkAvailability(false)
		c.send(frame)
		c.until(func(r response) bool { return r.Code == "hello" })
		c.conn.CloseNow()
		if _, err := decode([]byte(frame)); err == nil {
			t.Fatal("maintenance command reached gameplay")
		}
	}
	stop()

	for _, n := range []int{1, 32} {
		dir := t.TempDir()
		path := filepath.Join(dir, "account.db")
		db, _, err := openAccountVillage(path)
		if err != nil {
			t.Fatal(err)
		}
		err = db.Update(func(tx *bolt.Tx) error {
			b, err := tx.CreateBucket(recoveryCodes)
			if err != nil {
				return err
			}
			return b.Put([]byte("missing"), make([]byte, n))
		})
		db.Close()
		if err != nil {
			t.Fatal(err)
		}
		if db, _, err := openAccountVillage(path); err == nil {
			db.Close()
			t.Fatal("account world accepted malformed or orphaned recovery entry")
		}
		trusted := sha256.Sum256(readCopy(t, path))
		if err := copyVillage(path, filepath.Join(dir, "copy.db"), &trusted); err == nil {
			t.Fatal("corrupted recovery record survived validation")
		}
	}
}

func TestAccountRecoveryRollbackAndContention(t *testing.T) {
	path := filepath.Join(t.TempDir(), "accounts.db")
	db, h, err := openAccountVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	start := rand.Text()
	form := issueFor("Fern", start)
	form["type"] = "register"
	_, create, err := h.accounts.authorize(form)
	if err != nil {
		t.Fatal(err)
	}
	k, err := h.world.JoinAccount("Fern", create)
	if err != nil {
		t.Fatal(err)
	}
	h.world.Leave(k)
	issued, err := h.recovery(issueFor("Fern", start))
	if err != nil {
		t.Fatal(err)
	}
	prior := codeHash(k, issued.Code)
	failure := errors.New("injected write failure")
	err = db.Update(func(tx *bolt.Tx) error {
		if err := saveRecovery(tx, k, &verifier{verifierVersion}, prior, codeHash(k, rand.Text())); err != nil {
			return err
		}
		return failure
	})
	if !errors.Is(err, failure) {
		t.Fatal("missing transaction failure")
	}
	form["type"] = "login"
	if _, _, err = h.accounts.authorize(form); err != nil {
		t.Fatal("old login lost after rollback")
	}

	// Two independent requests consume the same saved code. Only the
	// winner's password and replacement code may work.
	passwords := [2]string{rand.Text(), rand.Text()}
	type result struct {
		i     int
		reply recoveryReply
		err   error
	}
	results := make(chan result, 2)
	for i, password := range passwords {
		go func() {
			reply, err := h.recovery(recoverFor("Fern", issued.Code, password))
			results <- result{i, reply, err}
		}()
	}
	a, b := <-results, <-results
	if a.err != nil {
		a, b = b, a
	}
	if a.err != nil || b.err == nil || b.reply.Code != "" || a.reply.Code == "" {
		t.Fatal("expected one successful use")
	}
	for i, password := range passwords {
		form["password"] = password
		if _, _, err = h.accounts.authorize(form); (err == nil) != (i == a.i) {
			t.Fatal("incorrect winning verifier")
		}
	}
	if _, err = h.recovery(recoverFor("Fern", a.reply.Code, rand.Text())); err != nil {
		t.Fatal("new code unavailable")
	}
}
