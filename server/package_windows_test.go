package main

import (
	"bufio"
	"context"
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// TestWindowsPackage runs trusted, locally built release binaries. Exercise
// the extracted PCK and the packaged server without starting the default
// launcher, using the player's settings or touching an existing village.
func TestWindowsPackage(t *testing.T) {
	folder := os.Getenv("BELLWATER_TEST_PACKAGE")
	if folder == "" {
		t.Skip("supply the extracted Bellwater directory for this revision")
	}
	if !filepath.IsAbs(folder) {
		t.Fatal("expected an absolute path")
	}
	for _, file := range []string{"Village.exe", "Bellwater.exe", "Bellwater.pck"} {
		if s, err := os.Stat(filepath.Join(folder, file)); err != nil || !s.Mode().IsRegular() || s.Size() == 0 {
			t.Fatal("missing packaged file", file)
		}
	}
	dir := t.TempDir()
	t.Setenv("APPDATA", dir)
	t.Setenv("LOCALAPPDATA", dir)
	ctx, cancel := context.WithTimeout(t.Context(), 100*time.Second)
	defer cancel()
	startVillage := func(dbName string) (string, func()) {
		t.Helper()
		run, stop := context.WithCancel(ctx)
		t.Cleanup(stop)
		cmd := exec.CommandContext(run, filepath.Join(folder, "Village.exe"), "-port", "0", "-save", filepath.Join(dir, dbName))
		cmd.Dir = dir
		log, err := cmd.StderrPipe()
		if err != nil {
			t.Fatal(err)
		}
		if err := cmd.Start(); err != nil {
			t.Fatal(err)
		}
		closed := false
		closeServer := func() {
			if !closed {
				closed = true
				stop()
				_ = cmd.Wait()
			}
		}
		t.Cleanup(closeServer)
		scan := bufio.NewScanner(log)
		if !scan.Scan() {
			t.Fatal("village did not start")
		}
		url := regexp.MustCompile(`ws://127\.0\.0\.1:[0-9]+/ws$`).FindString(scan.Text())
		if url == "" {
			t.Fatal("expected an ephemeral loopback listener")
		}
		return url, closeServer
	}
	type report struct {
		You       string
		Players   []string
		Connected bool
		XP        game.XP
		Inventory game.Inventory
		Position  [2]int
	}
	play := func(url, name, label, seconds, script string) func() report {
		t.Helper()
		file := filepath.Join(dir, label+".json")
		cmd := exec.CommandContext(ctx, filepath.Join(folder, "Bellwater.exe"),
			"--headless", "--audio-driver", "Dummy", "--resolution", "1600x900",
			"--log-file", filepath.Join(dir, label+".log"),
			"--", "--url="+url, "--name="+name, "--quit-after="+seconds, "--report="+file, "--auto="+script)
		cmd.Dir = dir
		if err := cmd.Start(); err != nil {
			t.Fatal(err)
		}
		wait := sync.OnceValue(cmd.Wait)
		t.Cleanup(func() { _ = wait() })
		return func() report {
			t.Helper()
			if err := wait(); err != nil {
				t.Fatal(label, err)
			}
			log, err := os.ReadFile(filepath.Join(dir, label+".log"))
			if err != nil || strings.Contains(string(log), "ERROR:") {
				t.Fatal(label, "release client log", err, string(log))
			}
			data, err := os.ReadFile(file)
			var r report
			if err != nil || json.Unmarshal(data, &r) != nil || !r.Connected || r.You != name {
				t.Fatal(label, "missing connected report", err)
			}
			return r
		}
	}
	url, stop := startVillage("fresh.db")
	// A new character can reach the tower while a neighbour finishes
	// the first quest. Keep both clients connected during the claim.
	pip := play(url, "Pip", "witness", "23", "move:41:11")
	fern := play(url, "Fern", "gather", "18", "accept:frame,wait:1,gather:t1,wait:6,gather:r1,wait:8,complete:frame")
	f := fern()
	p := pip()
	if !slices.Contains(f.Players, "Pip") || f.Inventory.Wood != 1 || f.Inventory.Ore != 1 ||
		f.XP.Woodcutting != 20 || f.XP.Mining != 20 || f.XP.Crafting != 10 ||
		p.Position != [2]int{41, 11} || p.Inventory != (game.Inventory{}) || p.XP != (game.XP{}) {
		t.Fatal("check independent progress", f, p)
	}
	stop()
	// The shipping command uses the same copy path for backup and recovery.
	for _, pair := range [][2]string{{"fresh.db", "backup.db"}, {"backup.db", "restored.db"}} {
		cmd := exec.CommandContext(ctx, filepath.Join(folder, "Village.exe"), "-save", pair[0], "-copy-save", pair[1])
		cmd.Dir = dir
		if out, err := cmd.CombinedOutput(); err != nil || !strings.Contains(string(out), "Verified local village copy") {
			t.Fatal("offline copy", err, string(out))
		}
	}
	url, stop = startVillage("restored.db")
	back := play(url, "Fern", "resume", "5", "accept:frame,wait:1,complete:frame")()
	if back.Inventory != f.Inventory || back.XP != f.XP || back.Position != f.Position {
		t.Fatal("unexpected changes after restart and attempted replay", back)
	}
	check := dial(t, url)
	check.checkAvailability(false)
	s := check.hello("Fern")
	if len(s.Quests) != 10 || s.Quests[0].Status != "complete" || s.Quests[6].ID != "soundings" || s.Quests[6].Status != "locked" || s.XP != f.XP {
		t.Fatal("first quest or locked survey branch changed")
	}
	if s.Quests[7].ID != "coldlight" || s.Quests[7].Status != "locked" || len(s.Nodes) != 12 || len(s.Activities) != 8 {
		t.Fatal("missing Lowmere story or harvest sites")
	}
	if len(s.Players) != 1 || len(s.Skills) != 19 || !s.MotionSupported || len(s.Clothier.Options) != 4 || s.Clothier.Options[1].Owned {
		t.Fatal("missing skills, compact updates or wardrobe locks")
	}
	if s.Map.Width != 56 || s.Map.Height != 29 || s.Map.Gate.Open || s.Map.SouthGate.Open || s.Map.SouthGate.Quest != "soundings" || len(s.Blocked) != 210 || s.Map.HollowGate.Open {
		t.Fatal("missing expanded map or unexpected gate access")
	}
	check.send(`{"type":"move","x":15,"y":23}`)
	check.until(func(r response) bool { return r.Code == "invalid" })
	check.send(`{"type":"motion","enabled":true}`)
	compact := check.until(func(r response) bool { return r.Type == "motion" })
	if compact.You != s.You || compact.Tick <= s.Tick || len(compact.Players) != 1 || compact.Players[0].Tile != s.Players[0].Tile {
		t.Fatal("incorrect compact update after restore")
	}
	check.send(`{"type":"motion","enabled":false}`)
	var full response
	for range 4 {
		full = check.until(func(r response) bool { return r.Type == "state" || r.Type == "motion" })
		if full.Type == "state" {
			break
		}
	}
	if full.Type != "state" || full.You != s.You || full.Inventory != f.Inventory || full.XP != f.XP || len(full.Quests) != 10 || full.Quests[0].Status != "complete" {
		t.Fatal("lost character data when resuming full snapshots")
	}
	check.conn.CloseNow()
	traveller := dial(t, url)
	town := traveller.hello("Pip")
	index := slices.IndexFunc(town.Players, func(p game.Player) bool { return p.Name == "Pip" })
	if town.Map.Region != "larkcross" || town.Map.Gate.Open || town.Map.SouthGate.Open || town.Map.HollowGate.Open ||
		town.Inventory != p.Inventory || town.XP != p.XP || town.Quests[0].Status != "available" ||
		index < 0 || town.Players[index].Tile != (game.Tile{X: 41, Y: 11}) {
		t.Fatal("town traveller lost position or shared quest credit")
	}
	traveller.conn.CloseNow()
	stop()

	// A second, independent save earns the route and ranks through game
	// orders. The release client must accept the new story and harvest a
	// real node for credit after receiving the expanded catalogue.
	db, w, err := openVillage(filepath.Join(dir, "basin.db"))
	if err != nil {
		t.Fatal(err)
	}
	func() {
		defer db.Close()
		earnMarshRanks(t, w)
	}()
	url, stop = startVillage("basin.db")
	basin := play(url, "Fern", "yew", "12", "accept:coldlight,wait:1,gather:t6")()
	if basin.Inventory.Yew != 1 || basin.XP.Woodcutting != 265 || basin.XP.Fishing != 200 {
		t.Fatal("release harvest", basin)
	}
	stop()
	url, stop = startVillage("basin.db")
	last := dial(t, url)
	defer last.conn.CloseNow()
	resumed := last.hello("Fern")
	if resumed.Map.Region != "lowmere" || !resumed.Map.SouthGate.Open || resumed.Inventory != basin.Inventory || resumed.XP != basin.XP ||
		len(resumed.Quests) != 10 || resumed.Quests[7].Status != "active" || len(resumed.Quests[7].Objectives) != 4 || resumed.Quests[7].Objectives[0].Current != 1 {
		t.Fatal("lost Lowmere task after restart")
	}
	if resumed.Map.HollowGate.Open || len(resumed.Monsters) != 4 || !resumed.Monsters[3].Locked {
		t.Fatal("partial story opened Bellglass Hollow")
	}
	last.send(`{"type":"move","x":37,"y":23}`)
	last.until(func(r response) bool { return r.Code == "invalid" })
	last.conn.CloseNow()
	stop()

	// A completed save at the mouth predates the expansion. Walk the
	// exported client through the new gate, then restart in the chamber.
	hollowLegacy(t, filepath.Join(dir, "hollow.db"), false)
	url, stop = startVillage("hollow.db")
	inside := play(url, "Fern", "cave", "7", "move:37:23")()
	if inside.Position != [2]int{37, 23} || inside.XP.Fishing != 340 || inside.Inventory.Chitin != 0 {
		t.Fatal("could not walk into the Hollow", inside)
	}
	stop()
	url, _ = startVillage("hollow.db")
	observer := dial(t, url)
	defer observer.conn.CloseNow()
	cave := observer.hello("Fern")
	if cave.Map.Region != "hollow" || !cave.Map.HollowGate.Open || !cave.Map.SouthGate.Open || cave.Map.Gate.Open ||
		len(cave.Monsters) != 4 || cave.Monsters[3].Locked || cave.Monsters[3].Rhythm != "toll" ||
		cave.XP != inside.XP || cave.Inventory != inside.Inventory || cave.Players[0].Tile != (game.Tile{X: 37, Y: 23}) {
		t.Fatal("wrong position, eligibility or progress after Hollow restore")
	}
	t.Log("Two release players, Larkcross return, replay refusal, motion fallback, Lowmere harvest and earned Hollow entry passed")
}
