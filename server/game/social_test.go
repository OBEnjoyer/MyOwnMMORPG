package game

import (
	"errors"
	"slices"
	"strings"
	"testing"
	"time"
)

func TestFriendUndoOnlyAfterOwnLatestRemoval(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Oak")
	join := func(name string) {
		key := enter(t, w, name)
		issue(t, w, a, "friend_add", name)
		w.Leave(key)
	}
	join("Milo")
	join("Pip")
	issue(t, w, a, "friend_remove", "Milo")
	commit := w.commit
	w.commit = func(Save) error { return errors.New("disk") }
	remove := Command{Type: "friend_remove", ID: "Pip"}
	if !errors.Is(w.Order(a, remove, epoch), ErrStorage) || w.removed[a].key != "milo" {
		t.Fatal("failed removal replaced undo")
	}
	w.commit = commit
	issue(t, w, a, "friend_remove", "Pip")
	add := Command{Type: "friend_add", ID: "PIP"}
	reject(t, w, a, "friend_add", "Milo")
	reject(t, w, b, "friend_add", "Pip")
	reject(t, w, b, "friend_remove", "Oak")
	issue(t, w, b, "friend_remove", "Pip")
	reject(t, w, b, "friend_add", "Pip")
	if w.Order(a, add, epoch.Add(-time.Second)) == nil {
		t.Fatal("accepted a time before removal")
	}
	w.commit = func(Save) error { return errors.New("disk") }
	if !errors.Is(w.Order(a, add, epoch), ErrStorage) || len(w.save.Friends) != 0 {
		t.Fatal("failed undo changed list")
	}
	w.commit = commit
	if err := w.Order(a, add, epoch.Add(10*time.Second-time.Nanosecond)); err != nil {
		t.Fatal("retry failed", err)
	}
	if len(w.removed) != 0 || !slices.Equal(w.Snapshot(a, epoch).Friends, []string{"Pip"}) || len(w.Snapshot(b, epoch).Friends) != 0 {
		t.Fatal("failed to consume private undo")
	}
}

func TestFriendUndoExpires(t *testing.T) {
	for _, reason := range []string{"leave", "command", "tick"} {
		t.Run(reason, func(t *testing.T) {
			w := memory(t)
			a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
			issue(t, w, a, "friend_add", "Pip")
			w.Leave(b)
			issue(t, w, a, "friend_remove", "Pip")
			until := epoch.Add(10 * time.Second)
			if err := w.Order(a, Command{Type: "friend_remove", ID: "Pip"}, until.Add(-time.Second)); err != nil {
				t.Fatal(err)
			}
			switch reason {
			case "leave":
				w.Leave(a)
				a = enter(t, w, "Fern")
				until = epoch.Add(9 * time.Second)
			case "tick":
				if _, err := w.Advance(until); err != nil || len(w.removed) != 0 {
					t.Fatal("stale undo on idle tick")
				}
			}
			offline := w.Order(a, Command{Type: "friend_add", ID: "Pip"}, until)
			unknown := w.Order(a, Command{Type: "friend_add", ID: "Nobody"}, until)
			if offline == nil || unknown == nil || offline.Error() != unknown.Error() || len(w.save.Friends) != 0 {
				t.Fatal("expired undo disclosed offline status or restored friend")
			}
		})
	}
}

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
