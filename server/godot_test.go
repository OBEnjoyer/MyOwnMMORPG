package main

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// This optional test speaks real Godot WebSocketPeer frames without needing
// to import the art project or touch the developer's character database.
func TestGodotPeer(t *testing.T) {
	bin := os.Getenv("GODOT_BIN")
	if bin == "" {
		t.Skip("set GODOT_BIN to the Godot executable")
	}
	url, _ := village(t, filepath.Join(t.TempDir(), "village.db"))
	ctx, cancel := context.WithTimeout(t.Context(), 20*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, bin, "--headless", "--script", "testdata/peer.gd", "--", url)
	out, err := cmd.CombinedOutput()
	t.Log(string(out))
	if err != nil || !strings.Contains(string(out), "PASS two Godot peers") {
		t.Fatalf("Godot probe failed: %v", err)
	}
}
