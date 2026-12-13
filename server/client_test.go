package main

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	"github.com/OBEnjoyer/MyOwnMMORPG/server/internal/clienttest"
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
	// Scene tests can change graphics and sound preferences. Keep their
	// user:// data away from the player's normal settings.
	for _, key := range []string{"APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME"} {
		t.Setenv(key, dir)
	}
	project := filepath.Join(dir, "client")
	// The external QA scripts use types from this particular client. Keep
	// both fixed throughout a long run, including later subtests.
	testDir := filepath.Join(dir, "tests")
	if err := os.CopyFS(testDir, os.DirFS("../tools/tests")); err != nil {
		t.Fatal(err)
	}
	copyGodotProject(t, project)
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
		if err != nil || godotErrors(out, slices.Contains(args, "res://tests/run_tests.gd")) || !bytes.Contains(out, []byte(want)) {
			t.Fatalf("Godot %v: %v\n%s", args, err, out)
		}
		if want != "" {
			t.Log(want)
		}
		return out
	}
	run(t, "", "--headless", "--import")
	// Keep standalone suites in the full run. A targeted playthrough
	// needs only the import and matching terrain manifest to start.
	t.Run("checks", func(t *testing.T) {
		run(t, "passed, 0 failed", "--headless", "--script", "res://tests/run_tests.gd", "--quit-after", "8000")
		run(t, "PASS level gates, progress, peer targets", "--headless", "--script", "res://tests/gathering_check.gd")
		run(t, "PASS keyboard, text focus", "--headless", "--script", "res://tests/control_check.gd")
		run(t, "PASS local selector", "--headless", "--script", "res://tests/welcome_check.gd")
	})
	manifest := run(t, "grid_tiles", "--headless", "--script", "res://tests/collision_manifest.gd")
	checkScenery(t, manifest)
	capture := os.Getenv("BELLWATER_CAPTURE")
	if capture != "" {
		if !filepath.IsAbs(capture) || filepath.Ext(capture) != ".png" {
			t.Fatal("BELLWATER_CAPTURE must be an absolute .png path")
		}
		for _, suffix := range []string{
			"", "-journal", "-alder", "-ore",
			"-workshop", "-sprite", "-ferry", "-chopping", "-willow", "-fishing",
			"-glimmer", "-mire", "-title", "-guide", "-guide-trader", "-guide-gear",
			"-friends", "-chat", "-valley", "-event", "-trader", "-staff", "-square", "-shore", "-sky",
			"-square-low", "-shore-low",
			"-patterns", "-coat", "-outfit", "-cape", "-staff-walk", "-tidebrand-walk",
			"-bracken", "-lantern", "-starwell", "-rowan",
			"-veilfin", "-rush", "-thread", "-dace", "-starlight",
			"-ridge-patterns", "-ridge-gear", "-charged", "-strongbox", "-bank", "-stored",
			"-orbit-wall", "-orbit-seam", "-orbit-square", "-orbit-box", "-orbit-south", "-orbit-mine",
			"-invite", "-revised", "-exchange", "-receipt",
			"-colours", "-dyebook", "-iven", "-clothier", "-madder", "-kingfisher",
			"-soundings", "-shoals", "-soundings-done", "-lock", "-pass", "-marsh", "-lowmere", "-hills",
			"-yew", "-myrtle", "-eel", "-shale",
			"-coldlight", "-coldlight-done", "-stored-yew", "-shale-sale",
			"-hollow-gate", "-hollow", "-toll", "-echo", "-aftertone", "-counter", "-weaver-loot",
			"-cave", "-cave-low", "-hollow-sealed", "-hollow-fade",
			"-chord", "-chord-done", "-chord-fitting",
			"-hollow-wall", "-hollow-pillar",
			"-mantle-pattern", "-mantle", "-mantle-low", "-late-ward", "-mend",
			"-idle-stretch", "-idle-trader", "-idle-carry",
			"-rain-shop", "-rain-staff", "-rain-walk", "-rain-notes", "-rain-win",
			"-ensemble", "-ensemble-cast",
			"-rare-patterns", "-rare-front", "-rare-cape", "-rare-pulse",
			"-field-spark", "-field-ward", "-field-finish",
			"-east-road", "-larkcross", "-belfry", "-market-street", "-town", "-town-low",
			"-measure", "-measure-tower", "-measure-done",
			"-tamsin", "-town-sales", "-tower-orders",
			"-millrace", "-millrace-fight", "-millrace-done",
		} {
			if _, err := os.Stat(strings.TrimSuffix(capture, ".png") + suffix + ".png"); !os.IsNotExist(err) {
				t.Fatal("choose new capture paths")
			}
		}
	}
	// The headless display resets the root window to 64x64 on startup
	// despite --resolution. Give tests that use real pointer events a
	// normal canvas on the first frame, before joining the duel. Leave
	// windowed runs and their capture scripts unchanged.
	duelScript := func(t *testing.T, script string) string {
		t.Helper()
		driver := filepath.Join(t.TempDir(), "viewport.gd")
		body := `extends "` + script + `"

func _initialize() -> void:
	super._initialize()
	await process_frame
	root.size = Vector2i(1600, 900)
`
		if err := os.WriteFile(driver, []byte(body), 0600); err != nil {
			t.Fatal(err)
		}
		return driver
	}
	scene := func(t *testing.T, url, script, want string, extra ...string) {
		t.Helper()
		mode := "--headless"
		if capture != "" {
			mode = "--windowed"
		} else if script == "res://tests/monster_loop.gd" {
			script = duelScript(t, script)
		}
		args := []string{mode, "--audio-driver", "Dummy", "--resolution", "1600x900", "--script", script, "--", "--url=" + url, "--name=Fern"}
		if filepath.Base(script) == "market_loop.gd" {
			args = append(args, "--camera=10,8,43,25,6.2")
		}
		if capture != "" {
			// Use dusk at the gate and daylight for material comparisons.
			// The server clock, inventory and player poses remain live.
			switch filepath.Base(script) {
			case "market_loop.gd", "scene_loop.gd", "veil_loop.gd", "bank_loop.gd", "orbit_loop.gd", "exchange_loop.gd", "colours_loop.gd", "soundings_loop.gd", "lowmere_loop.gd", "marsh_loop.gd", "hollow_loop.gd", "idle_loop.gd":
				args = append(args, "--sky=630,clear")
			case "starwell_loop.gd":
				args = append(args, "--sky=1080,clear")
			}
			args = append(args, "--screenshot="+capture)
		}
		run(t, want, append(args, extra...)...)
	}
	t.Run("network", func(t *testing.T) {
		url := realtimeVillage(t)
		run(t, "PASS two clients", "--headless", "--script", filepath.Join(testDir, "client_loop.gd"), "--", url)
	})
	t.Run("valley", func(t *testing.T) {
		if capture == "" {
			t.Skip("requires a rendered capture")
		}
		dest := strings.TrimSuffix(capture, ".png") + "-valley.png"
		run(t, "Screenshot saved", "--windowed", "--resolution", "1600x900", "--audio-driver", "Dummy", "--", "--url="+realtimeVillage(t), "--name=Fern", "--auto=move:15:8", "--camera=15,8,90,7,3.2", "--screenshot="+dest, "--screenshot-delay=6", "--quit-after=16")
	})
	t.Run("sky", func(t *testing.T) {
		if capture == "" {
			t.Skip("requires a rendered capture")
		}
		dest := strings.TrimSuffix(capture, ".png") + "-sky.png"
		run(t, "Screenshot saved", "--windowed", "--resolution", "1600x900", "--audio-driver", "Dummy", "--", "--url="+realtimeVillage(t), "--name=Fern", "--auto=move:15:8", "--camera=15,8,180,-24,2.35", "--screenshot="+dest, "--screenshot-delay=6", "--quit-after=16")
	})
	probe := func(t *testing.T, position string, setup ...func(*testing.T, *game.World)) {
		if capture == "" || os.Getenv("BELLWATER_CROWD") != "1" {
			t.Skip("requires BELLWATER_CROWD=1 and a capture path")
		}
		url := realtimeVillage(t, setup...)
		for _, name := range []string{"Milo", "Robin", "Kit", "Lark", "Bay", "Tess", "Parsley"} {
			peer := dial(t, url)
			peer.hello(name)
			// Drain state broadcasts and respond to heartbeat pings. The test
			// context is canceled before the per-socket cleanup callbacks run.
			done := make(chan struct{})
			go func() {
				defer close(done)
				for {
					if _, _, err := peer.conn.Read(t.Context()); err != nil {
						return
					}
				}
			}()
			t.Cleanup(func() { <-done })
		}
		out := run(t, "PASS eight players", "--windowed", "--disable-vsync", "--resolution", "1600x900", "--audio-driver", "Dummy", "--script", filepath.Join(testDir, "crowd.gd"), "--", "--url="+url, "--name=Fern", "--sky=630,clear", "--quality=high", "--screenshot="+capture, "--probe="+position)
		count := 0
		for line := range bytes.Lines(out) {
			if bytes.HasPrefix(line, []byte(strings.ToUpper(position)+" ")) {
				t.Logf("%s", line)
				count++
			}
		}
		if count != 4 {
			t.Fatalf("expected four quality presets, got %d", count)
		}
	}
	t.Run("crowd", func(t *testing.T) { probe(t, "square") })
	t.Run("shore", func(t *testing.T) { probe(t, "shore", earnMarshRanks) })
	t.Run("cave", func(t *testing.T) { probe(t, "cave", earnHollow) })
	t.Run("town", func(t *testing.T) { probe(t, "town") })
	t.Run("arrival", func(t *testing.T) {
		scene(t, realtimeVillage(t), filepath.Join(testDir, "arrival_loop.gd"), "PASS local title, guide, shared scenery, run, keyboard and bridge")
	})
	t.Run("social", func(t *testing.T) {
		scene(t, realtimeVillage(t), filepath.Join(testDir, "social_loop.gd"), "PASS shared sky, chat, speech, private friends and map, early and late Undo, offline Undo and rejoin")
	})
	t.Run("events", func(t *testing.T) {
		if !extended {
			t.Skip("set BELLWATER_FULL_TRADES=1 for two full harvest cycles")
		}
		scene(t, realtimeVillage(t), filepath.Join(testDir, "event_loop.gd"), "PASS two village events, one gift, no XP and clean dismissal")
	})
	t.Run("shopreceipt", func(t *testing.T) {
		scene(t, realtimeVillage(t), filepath.Join(testDir, "market_loop.gd"), "PASS canceled sale, unrelated gather, one confirmed thank you", "--receipt")
	})
	t.Run("market", func(t *testing.T) {
		if !extended {
			t.Skip("set BELLWATER_FULL_TRADES=1 for a full trading run")
		}
		scene(t, realtimeVillage(t), filepath.Join(testDir, "market_loop.gd"), "PASS seven sales, twelve marks, staff purchase, wear and removal")
	})
	gearRoute := func(t *testing.T, url, mode, expect, other string) {
		t.Helper()
		ctx, cancel := context.WithTimeout(t.Context(), 100*time.Second)
		defer cancel()
		driver, script, flag := "gear_witness.gd", "market_loop.gd", mode
		paired := map[string]string{
			"--field": "field_loop.gd", "--millrace": "millrace_loop.gd", "--alder": "alder_race.gd",
		}
		if shared, ok := paired[mode]; ok {
			script, driver, flag = shared, shared, "--watch"
		} else if mode == "--wardrobe" {
			script = "colours_loop.gd"
		}
		witness := exec.CommandContext(ctx, bin, "--headless", "--audio-driver", "Dummy", "--path", project, "--script", filepath.Join(testDir, driver), "--", "--url="+url, "--name=Milo", flag)
		var output bytes.Buffer
		witness.Stdout, witness.Stderr = &output, &output
		if err := witness.Start(); err != nil {
			t.Fatal(err)
		}
		defer func() {
			if t.Failed() {
				cancel()
			}
			if err := witness.Wait(); err != nil || bytes.Contains(output.Bytes(), []byte("ERROR:")) || !bytes.Contains(output.Bytes(), []byte(other)) {
				t.Errorf("second client: %v\n%s", err, output.String())
			} else {
				t.Log(other)
			}
		}()
		scene(t, url, filepath.Join(testDir, script), expect, mode)
	}
	t.Run("alder", func(t *testing.T) {
		gearRoute(t, realtimeVillage(t), "--alder", "PASS alder race Fern", "PASS alder race Milo")
	})
	t.Run("field", func(t *testing.T) {
		gearRoute(t, realtimeVillage(t), "--field", "PASS field pointer, Ward, six contacts and one victory", "PASS field observer, six contacts and private rewards")
	})
	t.Run("fieldroute", func(t *testing.T) {
		run(t, "PASS two fights from the playfield", "--headless", "--audio-driver", "Dummy", "--script", duelScript(t, "res://tests/combat_live.gd"), "--", "--url="+realtimeVillage(t), "--name=Fern")
	})
	t.Run("panels", func(t *testing.T) {
		run(t, "PASS simultaneous splashes, single presentation and duel input after panels", "--headless", "--audio-driver", "Dummy", "--script", "res://tests/combat_scene_check.gd")
		run(t, "PASS battle input, HUD, speech and reconnect", "--headless", "--audio-driver", "Dummy", "--script", "res://tests/qa_battle.gd")
	})
	t.Run("observer", func(t *testing.T) {
		run(t, "PASS two clients, ordered combat, journal, spectator privacy and reconnect", "--headless", "--audio-driver", "Dummy", "--script", "res://tests/qa_observer.gd", "--", "--url="+realtimeVillage(t))
	})
	t.Run("defeat", func(t *testing.T) {
		run(t, "Quick and four pulses, Down at (4,12)", "--headless", "--audio-driver", "Dummy", "--script", "res://tests/qa_observer.gd", "--", "--url="+realtimeVillage(t), "--defeat")
	})
	t.Run("poses", func(t *testing.T) {
		for _, test := range []struct{ script, want string }{
			{"motion", "combat motion"}, {"reaction", "reactions"},
			{"engage", "engage"}, {"victory", "victory"}, {"alert", "alert"},
			{"stride", "locomotion"}, {"ground", "ground"}, {"idle", "idle stance"},
			{"transition", "transitions"}, {"gather", "gathering motion"},
			{"work", "work motion"}, {"bench", "bench"}, {"exchange", "exchange"},
		} {
			t.Run(test.script, func(t *testing.T) {
				run(t, "PASS "+test.want+":", "--headless", "--audio-driver", "Dummy", "--script", "res://tests/"+test.script+"_check.gd")
			})
		}
	})
	t.Run("streets", func(t *testing.T) {
		run(t, "PASS street clearance", "--headless", "--audio-driver", "Dummy", "--script", "res://tests/qa_streets.gd")
	})
	// Exercise the isolated generators without opening the system audio
	// device. These checks do not establish how the game sounds in play.
	t.Run("audio", func(t *testing.T) {
		for _, test := range []struct {
			script, want string
			flags        []string
		}{
			{"combat_audio", "four voices, mute and shutdown, 0 failures", nil},
			{"combat_contact_audio", "Contact failures: 0", []string{"--require-contact"}},
			{"combat_overlap_audio", "Contact overlap failures 0", []string{"--require-encounter", "--require-splats"}},
			{"arrival_audio", "Arrival failures: 0", []string{"--require-encounter", "--require-deck"}},
			{"pulse_audio", "Pulse failures: 0", []string{"--require-overlay"}},
			{"workshop_audio", "Workshop failures: 0", []string{"--require-patterns"}},
			{"gather_audio", "Gather audio: 0 failures", []string{"--require-motion", "--require-kneel", "--require-harvest", "--require-winner"}},
			{"gather_audio_mix", "Gather mix: 0 failures", nil},
			{"gather_audio_score", "Score: 0 failures", nil},
			{"travel_audio", "Travel failures: 0", []string{"--require-encounter"}},
			{"river_audio", "River audio: 0 failures", nil},
			{"river_combat", "River combat: 0 failures", []string{"--require-encounter"}},
			{"river_sound_study", "mist: ", nil},
		} {
			t.Run(test.script, func(t *testing.T) {
				args := []string{"--headless", "--audio-driver", "Dummy", "--script", "res://tests/" + test.script + ".gd", "--"}
				run(t, test.want, append(args, test.flags...)...)
			})
		}
	})
	t.Run("gear", func(t *testing.T) {
		if !extended {
			t.Skip("set BELLWATER_FULL_TRADES=1 to make the coat")
		}
		gearRoute(t, realtimeVillage(t), "--gear", "PASS mint to flax, cloth, coat, wear and removal", "PASS remote coat changed and restored")
	})
	t.Run("ridgegear", func(t *testing.T) {
		if !extended {
			t.Skip("set BELLWATER_FULL_TRADES=1 for both ridge patterns")
		}
		gearRoute(t, realtimeVillage(t, earnRidgeSupplies), "--ridge", "PASS earned circlet and guard", "PASS remote circlet and guard")
	})
	t.Run("mantle", func(t *testing.T) {
		gearRoute(t, realtimeVillage(t, earnMantleSupplies), "--mantle", "PASS mantle craft, late Ward and return", "PASS remote mantle equipped and removed")
	})
	t.Run("raregear", func(t *testing.T) {
		path := filepath.Join(t.TempDir(), "rare.db")
		rareSupplies(t, path, false, false)
		db, w, err := openVillage(path)
		if err != nil {
			t.Fatal(err)
		}
		h := newHub(w)
		url := liveTestWorld(t, db, h, httptest.NewServer(h))
		gearRoute(t, url, "--raregear", "PASS four rare crafts, visible outfit and first pulse", "PASS remote rare outfit and retreat")
	})
	t.Run("rainstaff", func(t *testing.T) {
		gearRoute(t, realtimeVillage(t, earnRainMarks), "--rainstaff", "PASS Rainchord purchase and six Sparks", "PASS remote Rainchord notes and victory")
	})
	t.Run("idle", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnIdleStaff), filepath.Join(testDir, "idle_loop.gd"), "PASS idle gestures and carry transition")
	})
	t.Run("orbit", func(t *testing.T) {
		if capture == "" {
			t.Skip("requires a rendered capture")
		}
		scene(t, realtimeVillage(t, prepareVeilfin), filepath.Join(testDir, "orbit_loop.gd"), "PASS six orbit captures")
	})
	t.Run("bank", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnStrongboxSupplies), filepath.Join(testDir, "bank_loop.gd"), "PASS strongbox split, deposit, withdraw and reconnect")
	})
	t.Run("decline", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnExchangeSupplies), "res://tests/exchange_loop.gd", "PASS exchange invite, offers, double confirmation, settlement and decline")
	})
	t.Run("exchange", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnExchangeSupplies), filepath.Join(testDir, "exchange_loop.gd"), "PASS invite, cancel, changed offer, two confirmations and receipts")
	})
	t.Run("lowmere", func(t *testing.T) {
		script := filepath.Join(testDir, "lowmere_loop.gd")
		scene(t, realtimeVillage(t), script, "PASS locked Lowmere", "--unearned")
		scene(t, realtimeVillage(t, earnLowmere), script, "PASS Lowmere, two banks, bridge, reconnect, and return")
	})
	t.Run("marsh", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnMarshRanks), filepath.Join(testDir, "marsh_loop.gd"), "PASS four Lowmere harvests, progress, rewards and reconnect")
	})
	t.Run("larkcross", func(t *testing.T) {
		scene(t, realtimeVillage(t), filepath.Join(testDir, "lowmere_loop.gd"), "PASS Larkcross road, tower, reconnect and return", "--town")
	})
	t.Run("measure", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnMeasureSupplies), filepath.Join(testDir, "soundings_loop.gd"), "PASS workshop, bridge stride, tower and one claim", "--measure")
	})
	t.Run("millrace", func(t *testing.T) {
		gearRoute(t, realtimeVillage(t, earnMillraceAccess), "--millrace", "PASS Millrace discovery, knock cycle, practice, journal, rewards and rejoin", "PASS observer saw the knocks, shared rest and private trail after rejoin")
	})
	t.Run("tamsin", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnTowerGoods), filepath.Join(testDir, "market_loop.gd"), "PASS Tamsin, workshop sales and return to Nella", "--tamsin")
	})
	t.Run("hollow", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnHollow), filepath.Join(testDir, "hollow_loop.gd"), "PASS Bellglass Hollow, three beats, counter, reconnect and return")
	})
	t.Run("ensemble", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnEnsemble), filepath.Join(testDir, "hollow_loop.gd"), "PASS combined bonuses in a small window", "--ensemble")
	})
	t.Run("chord", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnChordSupplies), filepath.Join(testDir, "hollow_loop.gd"), "PASS counter, fitting, one claim and restored ninth story", "--chord")
	})
	t.Run("motion", func(t *testing.T) {
		scene(t, realtimeVillage(t), "res://tests/motion_loop.gd", "PASS motion frames")
	})
	t.Run("soundings", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnSoundingSupplies), filepath.Join(testDir, "soundings_loop.gd"), "PASS shipwright, shoals, Mireback and permanent XP")
	})
	t.Run("clothier", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnColourSamples), "res://tests/clothier_loop.gd", "PASS clothier window")
	})
	t.Run("colours", func(t *testing.T) {
		gearRoute(t, realtimeVillage(t, earnColourSamples), "--wardrobe", "PASS earned and purchased colours, one payment and badge", "PASS remote blue, red, original and blue with badge after reconnect")
	})
	t.Run("return", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnLantern), filepath.Join(testDir, "return_loop.gd"), "PASS reconnect chose newly active story")
	})
	t.Run("veil", func(t *testing.T) {
		scene(t, realtimeVillage(t, prepareVeilfin), filepath.Join(testDir, "veil_loop.gd"), "PASS Veilfin, two rhythms, ward, loot and final story")
	})
	t.Run("starwell", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnLantern), filepath.Join(testDir, "starwell_loop.gd"), "PASS fourth quest, personal gate, sunstone and return")
	})
	t.Run("outfit", func(t *testing.T) {
		scene(t, realtimeVillage(t, earnOutfit), filepath.Join(testDir, "market_loop.gd"), "PASS complete earned outfit", "--outfit")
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

// Only the negative certificate tests in run_tests.gd intentionally
// trigger mbedTLS verification errors. The runner independently checks
// the error scope. Never allow this diagnostic in a live client run.
func godotErrors(output []byte, unit bool) bool {
	rejections := 0
	for line := range bytes.Lines(output) {
		if !bytes.Contains(line, []byte("ERROR:")) {
			continue
		}
		if unit && bytes.Equal(bytes.TrimSpace(line), []byte("ERROR: TLS handshake error: -9984")) && rejections < 2 {
			rejections++
			continue
		}
		return true
	}
	return false
}

// Leave editor caches and local settings alone.
func copyGodotProject(t *testing.T, project string) {
	t.Helper()
	err := clienttest.CopyProject("../client", project)
	if err != nil {
		t.Fatal(err)
	}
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

func realtimeVillage(t *testing.T, setup ...func(*testing.T, *game.World)) string {
	s, w, err := openVillage(filepath.Join(t.TempDir(), "village.db"))
	if err != nil {
		t.Fatal(err)
	}
	for _, prepare := range setup {
		prepare(t, w)
	}
	h := newHub(w)
	ts := httptest.NewServer(h)
	return liveTestWorld(t, s, h, ts)
}

func liveTestWorld(t *testing.T, s *store, h *hub, ts *httptest.Server) string {
	t.Helper()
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
