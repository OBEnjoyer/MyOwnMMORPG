package main

import (
	"bytes"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func TestSocialChatAndFriendsAcrossSockets(t *testing.T) {
	path := filepath.Join(t.TempDir(), "friends.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":9,"slots":{"fern":{"name":"Fern","x":10,"y":8,"inventory":{"dust":2},"xp":{"magic":20}}},"ready_at":{},"contributors":{},"monster_ready_at":{}}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, stop := village(t, path)
	a, b := dial(t, url), dial(t, url)
	prior := a.hello("Fern")
	if prior.Inventory.Dust != 2 || prior.XP.Magic != 20 || prior.Friends == nil {
		t.Fatal("migration")
	}
	b.hello("Pip")
	for _, bad := range []string{
		`{"type":"friend_add","name":"Pip","owner":"Pip"}`,
		`{"type":"chat","channel":"world","text":"x","from":"Pip"}`,
		`{"type":"chat","channel":"world","text":"x","text":"y"}`,
		`{"type":"chat","channel":"other","text":"x"}`,
	} {
		a.send(bad)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"friend_add","name":"pip"}`)
	a.until(func(r response) bool { return slices.Equal(r.Friends, []string{"Pip"}) })
	a.send(`{"type":"chat","channel":"local","text":"River stones"}`)
	for _, c := range []client{a, b} {
		r := c.until(func(r response) bool { return r.Type == "chat" })
		if r.From != "Fern" || r.Channel != "local" || r.Text != "River stones" {
			t.Fatal("bad local event")
		}
	}
	b.send(`{"type":"move","x":17,"y":8}`)
	away := b.until(func(r response) bool { return r.Players[1].X == 17 })
	if len(away.Friends) > 0 {
		t.Fatal("private friends leaked")
	}
	a.send(`{"type":"chat","channel":"local","text":"Only nearby"}`)
	a.until(func(r response) bool { return r.Type == "chat" && r.Text == "Only nearby" })
	a.send(`{"type":"chat","channel":"world","text":"Across the river"}`)
	r := b.until(func(r response) bool { return r.Type == "chat" })
	if r.Text != "Across the river" || r.Channel != "global" {
		t.Fatal("distant client saw local chat")
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	stop()
	raw, err := os.ReadFile(path)
	if err != nil || bytes.Contains(raw, []byte("River stones")) || bytes.Contains(raw, []byte("Across the river")) {
		t.Fatal("chat in database or read error")
	}
	url, stop = village(t, path)
	a = dial(t, url)
	r = a.hello("Fern")
	if !slices.Equal(r.Friends, []string{"Pip"}) || r.Inventory != prior.Inventory || r.XP != prior.XP {
		t.Fatal("friend or progress lost")
	}
	a.send(`{"type":"friend_remove","name":"PIP"}`)
	a.until(func(r response) bool { return len(r.Friends) == 0 })
	a.send(`{"type":"friend_add","name":"pip"}`)
	a.until(func(r response) bool { return slices.Equal(r.Friends, []string{"Pip"}) })
	a.send(`{"type":"friend_remove","name":"Pip"}`)
	a.until(func(r response) bool { return len(r.Friends) == 0 })
	a.conn.CloseNow()
	stop()
	url, _ = village(t, path)
	a = dial(t, url)
	if len(a.hello("Fern").Friends) != 0 {
		t.Fatal("removed friend restored")
	}
	a.send(`{"type":"friend_add","name":"Pip"}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
}

func TestChatQuotaAndBackpressure(t *testing.T) {
	db, w, err := openVillage(filepath.Join(t.TempDir(), "village.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	h := newHub(w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	p := peer{out: make(chan any, 8), cancel: func() { t.Fatal("chat canceled player") }}
	h.online[k] = p
	for range 6 {
		p.out <- struct{}{}
	}
	now := time.Now()
	cmd := game.Command{Type: "chat", Channel: "local", Text: "Hello"}
	for range 4 {
		if err := h.chat(k, cmd, now); err != nil {
			t.Fatal(err)
		}
	}
	w.Leave(k)
	if _, err := w.Join("Fern"); err != nil {
		t.Fatal(err)
	}
	if h.chat(k, cmd, now.Add(4*time.Second)) == nil || len(p.out) != 6 {
		t.Fatal("rate or backpressure")
	}
	if h.chat(k, cmd, now.Add(5*time.Second)) != nil {
		t.Fatal("quota did not recover")
	}
}
