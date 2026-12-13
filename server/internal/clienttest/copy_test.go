package clienttest

import (
	"os"
	"path/filepath"
	"testing"
)

func TestCopyProjectSkipsEditorCache(t *testing.T) {
	root := t.TempDir()
	source, target := filepath.Join(root, "src"), filepath.Join(root, "out")
	for _, dir := range []string{"assets", ".godot/imported"} {
		path := filepath.Join(source, dir)
		if err := os.MkdirAll(path, 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(path, "fixture"), []byte("a"), 0600); err != nil {
			t.Fatal(err)
		}
	}
	if err := CopyProject(source, target); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(target, ".godot")); !os.IsNotExist(err) {
		t.Fatal("copied editor cache", err)
	}
	if b, err := os.ReadFile(filepath.Join(target, "assets", "fixture")); err != nil || string(b) != "a" {
		t.Fatal("missing asset", err)
	}
	if err := CopyProject(filepath.Join(root, "absent"), target); err == nil {
		t.Fatal("missing project ignored")
	}
}
