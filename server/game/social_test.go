package game

import (
	"errors"
	"slices"
	"strings"
	"testing"
)

func TestFriendsPrivateAtomicAndIndependent(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
	cmd := func(kind, name string) error { return w.Order(a, Command{Type: kind, ID: name}, epoch) }
	w.Leave(b)
	if cmd("friend_add", "Pip") == nil || cmd("friend_add", "Nobody") == nil || cmd("friend_add", "FERN") == nil {
		t.Fatal("allowed self or offline lookup")
	}
	b = enter(t, w, "Pip")
	issue(t, w, a, "gather", "t1")
	real := w.commit
	fault := func(Save) error { return errors.New("write failure") }
	w.commit = fault
	if !errors.Is(cmd("friend_add", "Pip"), ErrStorage) || len(w.save.Friends) != 0 {
		t.Fatal("add survived failed save")
	}
	w.commit = real
	for _, name := range []string{"pIP", "Pip"} {
		if err := cmd("friend_add", name); err != nil {
			t.Fatal(err)
		}
	}
	if w.active[a].target != "t1" || !slices.Equal(w.Snapshot(a, epoch).Friends, []string{"Pip"}) || len(w.Snapshot(b, epoch).Friends) != 0 {
		t.Fatal("friendship leaked or interrupted gathering")
	}
	snapshot := w.Snapshot(a, epoch)
	snapshot.Friends[0] = "Unknown"
	w.Leave(b)
	w.commit = fault
	if !errors.Is(cmd("friend_remove", "Pip"), ErrStorage) || !slices.Equal(w.save.friendsOf(a), []string{"Pip"}) {
		t.Fatal("remove survived failed save")
	}
	w.commit = real
	for range 2 {
		if err := cmd("friend_remove", "pip"); err != nil {
			t.Fatal(err)
		}
	}
	if len(w.save.Friends) != 0 {
		t.Fatal("offline removal failed")
	}
	for _, list := range [][]string{nil, {"fern"}, {"missing"}, {"pip", "pip"}, {"Pip"}} {
		bad := w.save
		bad.Friends = map[string][]string{"fern": list}
		if bad.Validate() == nil {
			t.Fatal("accepted corrupt list", list)
		}
	}
}

func TestChatDistanceAndPlainText(t *testing.T) {
	w := memory(t)
	a, b, c := enter(t, w, "Fern"), enter(t, w, "Pip"), enter(t, w, "Rose")
	for k, x := range map[string]int{b: 16, c: 17} {
		slot := w.save.Slots[k]
		slot.Tile = Tile{x, 8}
		w.save.Slots[k] = slot
	}
	msg, to, err := w.Chat(a, "local", "  [test] 河岸  ")
	slices.Sort(to)
	if err != nil || msg.From != "Fern" || msg.Text != "[test] 河岸" || !slices.Equal(to, []string{a, b}) {
		t.Fatal("local recipients", to, err)
	}
	_, to, err = w.Chat(a, "global", strings.Repeat("🌿", 160))
	if err != nil || len(to) != 3 {
		t.Fatal("world delivery")
	}
	for _, text := range []string{"", "  ", "a\nb", "a\tb", "x\u202ey", strings.Repeat("水", 161), string([]byte{0xff})} {
		if _, _, err := w.Chat(a, "local", text); err == nil {
			t.Fatal("accepted invalid text")
		}
	}
	for _, channel := range []string{"friends", "Local", "system", ""} {
		if _, _, err := w.Chat(a, channel, "hello"); err == nil {
			t.Fatal("accepted invalid channel")
		}
	}
	w.Leave(a)
	if _, _, err := w.Chat(a, "world", "hello"); err == nil {
		t.Fatal("offline sender")
	}
}
