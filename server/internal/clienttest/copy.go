// Package clienttest stages disposable clients for headless integration tests.
package clienttest

import (
	"io/fs"
	"os"
	"path/filepath"
)

// CopyProject excludes editor caches, symlinks and nonregular files.
func CopyProject(clientDir, project string) error {
	source := os.DirFS(clientDir)
	return fs.WalkDir(source, ".", func(path string, d fs.DirEntry, err error) error {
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
}
