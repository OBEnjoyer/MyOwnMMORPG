package game

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/internal/clienttest"
)

// Exercise a plausible large private frame. The wire budget belongs to
// the Godot reader. No slot names, inventory or login data come from disk.
func TestCrowdedJournalFrame(t *testing.T) {
	w := memory(t)
	var friends []string
	for i := range MaxFriends {
		name := fmt.Sprintf("FriendPrivate%03d", i)
		key := strings.ToLower(name)
		w.save.Slots[key] = Character{Name: name, Tile: Tile{10, 8}}
		friends = append(friends, key)
	}
	for i := range 16 {
		k := enter(t, w, fmt.Sprintf("VillagerLong%04d", i))
		c := w.save.Slots[k]
		c.Quests = Journal{}
		for _, q := range stories {
			counts := map[string]int{}
			for _, o := range q.Objectives {
				counts[o.event] = o.Required
			}
			c.Quests[q.ID] = Progress{"complete", counts}
		}
		c.Apparel = Apparel{
			Body: "reed_coat", Amulet: "moon_pendant", Boots: "briar_boots", Gloves: "pearl_gloves",
			Cape: "chime_mantle", Head: "dusk_circlet", Shield: "bracken_guard",
		}
		c.Equipped, c.Hand = "badge", "rain_staff"
		for _, skill := range tracks {
			*c.XP.counter(skill.ID) = 120000
		}
		c.Bank.Revision = 100
		for _, id := range bankItems {
			if id != "badge" && c.slot(id) == nil {
				*c.Inventory.bankStack(id) = 9000
				*c.Bank.Items.bankStack(id) = MaxStack
			}
		}
		if i == 0 {
			w.save.Friends[k] = friends
		}
		if i < len(monsters) {
			m := monsters[i]
			for _, cell := range m.Tile.neighbors() {
				if c.Quests.walkable(cell) {
					c.Tile = cell
					break
				}
			}
			w.save.Slots[k] = c
			w.active[k] = plan{battle: battle{id: m.ID, hp: m.MaxHP, playerHP: m.PlayerMaxHP, pulseIn: 1}}
			issue(t, w, k, "technique", "quick")
		} else {
			c.Tile = Tile{8, 7}
			w.save.Slots[k] = c
			issue(t, w, k, "gather", "t1")
		}
	}
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	seen, biggest := 0, 0
	var private []byte
	w.Broadcast(epoch, func(_ string, s State) {
		seen++
		if len(s.Impacts) != 2*len(monsters) || len(s.Players) != 16 || len(s.Quests) != len(stories) {
			t.Fatal("incomplete village frame")
		}
		gathering := 0
		for _, p := range s.Players {
			if p.Gather != nil {
				gathering++
			}
		}
		if gathering != 16-len(monsters) {
			t.Fatal("missing harvests", gathering)
		}
		var frame bytes.Buffer
		if err := json.NewEncoder(&frame).Encode(s); err != nil {
			t.Fatal(err)
		}
		if frame.Len() > 65536 {
			t.Fatal("exceeds Godot message limit", frame.Len())
		}
		owner := s.You == "VillagerLong0000"
		if owner != bytes.Contains(frame.Bytes(), []byte("FriendPrivate")) || !owner && len(s.Friends) != 0 {
			t.Fatal("private friend list crossed connections")
		}
		biggest = max(biggest, frame.Len())
		if len(s.Friends) == MaxFriends {
			private = frame.Bytes()
		}
	})
	if seen != 16 {
		t.Fatal("missing recipients", seen)
	}
	t.Logf("Largest JSON frame including newline: %d bytes, %d online, %d simultaneous encounters, %d friends", biggest, seen, len(monsters), len(friends))
	if len(private) != biggest {
		t.Fatal("expected the frame with the full friend list")
	}
	if os.Getenv("BELLWATER_CLIENT_TEST") == "1" && os.Getenv("GODOT_BIN") != "" {
		readCrowdedFrame(t, private)
	}
}

func readCrowdedFrame(t *testing.T, frame []byte) {
	t.Helper()
	bin := os.Getenv("GODOT_BIN")
	dir := t.TempDir()
	for _, key := range []string{"APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME"} {
		t.Setenv(key, dir)
	}
	project := filepath.Join(dir, "client")
	if err := clienttest.CopyProject("../../client", project); err != nil {
		t.Fatal(err)
	}
	file := filepath.Join(dir, "crowd.json")
	if err := os.WriteFile(file, frame, 0600); err != nil {
		t.Fatal(err)
	}
	check, err := filepath.Abs("../../tools/tests/crowded_check.gd")
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 2*time.Minute)
	defer cancel()
	for _, args := range [][]string{{"--import"}, {"--script", check, "--", file}} {
		cmd := exec.CommandContext(ctx, bin, append([]string{"--path", project, "--headless", "--audio-driver", "Dummy"}, args...)...)
		out, err := cmd.CombinedOutput()
		if err != nil || bytes.Contains(out, []byte("ERROR:")) || (args[0] == "--script" && !bytes.Contains(out, []byte("PASS crowded frame"))) {
			t.Fatalf("crowded frame %s: %v\n%s", args[0], err, out)
		}
	}
}
