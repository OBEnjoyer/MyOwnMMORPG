package main

import (
	"bytes"
	"context"
	"encoding/json"
	"io/fs"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// TestClientLoop runs the actual game's network layer and 3D scene with
// isolated databases at the production tick rate. The rendered test is
// opt-in because a graphics device and a window are required.
func TestClientLoop(t *testing.T) {
	bin := os.Getenv("GODOT_BIN")
	if bin == "" || os.Getenv("BELLWATER_CLIENT_TEST") != "1" {
		t.Skip("set GODOT_BIN and BELLWATER_CLIENT_TEST=1")
	}
	dir := t.TempDir()
	project := filepath.Join(dir, "client")
	// Import a clean copy. Leave editor caches and local settings alone.
	source := os.DirFS("../client")
	err := fs.WalkDir(source, ".", func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			if d.Name() == ".godot" {
				return fs.SkipDir
			}
			return os.MkdirAll(filepath.Join(project, path), 0700)
		}
		if !d.Type().IsRegular() {
			return nil
		}
		data, err := fs.ReadFile(source, path)
		if err != nil {
			return err
		}
		return os.WriteFile(filepath.Join(project, path), data, 0600)
	})
	if err != nil {
		t.Fatal(err)
	}
	extended := os.Getenv("BELLWATER_FULL_TRADES") == "1"
	run := func(t *testing.T, want string, args ...string) []byte {
		t.Helper()
		timeout := 120 * time.Second
		if extended {
			timeout = 200 * time.Second
		}
		ctx, cancel := context.WithTimeout(t.Context(), timeout)
		defer cancel()
		cmd := exec.CommandContext(ctx, bin, append([]string{"--path", project}, args...)...)
		out, err := cmd.CombinedOutput()
		if err != nil || bytes.Contains(out, []byte("ERROR:")) || !bytes.Contains(out, []byte(want)) {
			t.Fatalf("Godot %v: %v\n%s", args, err, out)
		}
		if want != "" {
			t.Log(want)
		}
		return out
	}
	run(t, "", "--headless", "--import")
	run(t, "passed, 0 failed", "--headless", "--script", "res://tests/run_tests.gd", "--quit-after", "8000")
	run(t, "PASS level gates, progress, peer targets", "--headless", "--script", "res://tests/gathering_check.gd")
	run(t, "PASS keyboard, text focus", "--headless", "--script", "res://tests/control_check.gd")
	run(t, "PASS local selector", "--headless", "--script", "res://tests/welcome_check.gd")
	manifest := run(t, "grid_tiles", "--headless", "--script", "res://tests/collision_manifest.gd")
	checkScenery(t, manifest)
	testDir, err := filepath.Abs("../tools/tests")
	if err != nil {
		t.Fatal(err)
	}
	capture := os.Getenv("BELLWATER_CAPTURE")
	if capture != "" {
		if !filepath.IsAbs(capture) || filepath.Ext(capture) != ".png" {
			t.Fatal("BELLWATER_CAPTURE must be an absolute .png path")
		}
		for _, suffix := range []string{"", "-journal", "-alder", "-ore", "-workshop", "-sprite", "-ferry", "-chopping", "-willow", "-fishing", "-glimmer", "-mire", "-title", "-guide", "-friends", "-chat"} {
			if _, err := os.Stat(strings.TrimSuffix(capture, ".png") + suffix + ".png"); !os.IsNotExist(err) {
				t.Fatal("choose new capture paths")
			}
		}
	}
	scene := func(t *testing.T, url, script, want string) {
		t.Helper()
		mode := "--headless"
		if capture != "" {
			mode = "--windowed"
		}
		args := []string{mode, "--audio-driver", "Dummy", "--resolution", "1600x900", "--script", script, "--", "--url=" + url, "--name=Fern"}
		if capture != "" {
			args = append(args, "--screenshot="+capture)
		}
		run(t, want, args...)
	}
	t.Run("network", func(t *testing.T) {
		url := realtimeVillage(t)
		run(t, "PASS two clients", "--headless", "--script", filepath.Join(testDir, "client_loop.gd"), "--", url)
	})
	t.Run("arrival", func(t *testing.T) {
		scene(t, realtimeVillage(t), filepath.Join(testDir, "arrival_loop.gd"), "PASS local title, guide, shared scenery, run, keyboard and bridge")
	})
	t.Run("social", func(t *testing.T) {
		scene(t, realtimeVillage(t), filepath.Join(testDir, "social_loop.gd"), "PASS shared sky, chat, speech, private friends and map")
	})
	t.Run("scene", func(t *testing.T) {
		url := realtimeVillage(t)
		ctx, cancel := context.WithCancel(t.Context())
		var log bytes.Buffer
		peer := exec.CommandContext(ctx, bin, "--headless", "--path", project, "--", "--name=Milo", "--url="+url, "--quit-after=110")
		peer.Stdout, peer.Stderr = &log, &log
		if err := peer.Start(); err != nil {
			cancel()
			t.Fatal(err)
		}
		defer func() {
			cancel()
			peer.Wait()
			if bytes.Contains(log.Bytes(), []byte("ERROR:")) || t.Failed() {
				t.Errorf("second client:\n%s", log.String())
			}
		}()
		scene(t, url, filepath.Join(testDir, "scene_loop.gd"), "PASS two character views, four activities, two quests")
	})
	t.Run("gathering", func(t *testing.T) {
		scene(t, realtimeVillage(t), "res://tests/gathering_loop.gd", "PASS cancellation, personal speed, willow reward, sustained fishing and HUD")
	})
	t.Run("monsters", func(t *testing.T) {
		scene(t, realtimeVillage(t), "res://tests/monster_loop.gd", "PASS two victories, loot, four techniques and server XP")
	})
	t.Run("workshop", func(t *testing.T) {
		want := "PASS three quests, workshop, equipment, cooking, reed guard and skill XP"
		if extended {
			want = "PASS all 15 skills and four permanent ferry contributions"
		}
		scene(t, realtimeVillage(t), "res://tests/workshop_loop.gd", want)
	})
}

func checkScenery(t *testing.T, output []byte) {
	t.Helper()
	for line := range bytes.Lines(output) {
		if !bytes.HasPrefix(line, []byte("{")) {
			continue
		}
		var data struct {
			Tiles []game.Tile `json:"grid_tiles"`
		}
		if err := json.Unmarshal(line, &data); err != nil {
			t.Fatal(err)
		}
		if !slices.Equal(data.Tiles, game.Scenery()) {
			t.Fatalf("client solids %v differ from server %v", data.Tiles, game.Scenery())
		}
		return
	}
	t.Fatal("missing collision manifest")
}

func realtimeVillage(t *testing.T) string {
	s, w, err := openVillage(filepath.Join(t.TempDir(), "village.db"))
	if err != nil {
		t.Fatal(err)
	}
	h := newHub(w)
	ts := httptest.NewServer(h)
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() { defer close(done); h.run(ctx) }()
	t.Cleanup(func() {
		cancel()
		<-done
		ts.Close()
		deadline := time.Now().Add(3 * time.Second)
		for len(h.slots) > 0 && time.Now().Before(deadline) {
			time.Sleep(10 * time.Millisecond)
		}
		if len(h.slots) > 0 {
			t.Error("client still connected")
		}
		if err := s.Close(); err != nil {
			t.Error(err)
		}
	})
	return "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
}
