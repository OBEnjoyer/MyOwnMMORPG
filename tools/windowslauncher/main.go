// Start the packaged client only after the matching local server opens the
// intended save and binds its own listener. No connection to an older village.
package main

import (
	"bufio"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
)

const endpoint = "ws://127.0.0.1:18787/ws"

// Set from the tracked revision by PackageWindows.ps1.
var revision string

func main() {
	exe, err := os.Executable()
	if err == nil {
		err = run(filepath.Dir(exe), os.Getenv("LOCALAPPDATA"), revision)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func run(folder, profile, version string) error {
	if !filepath.IsAbs(profile) || len(version) != 8 || strings.Trim(version, "0123456789abcdef") != "" {
		return errors.New("missing Windows profile or package version")
	}
	server := filepath.Join(folder, "Village.exe")
	client := filepath.Join(folder, "Bellwater.exe")
	for _, path := range []string{server, client, filepath.Join(folder, "Bellwater.pck")} {
		if info, err := os.Stat(path); err != nil || !info.Mode().IsRegular() || info.Size() == 0 {
			return errors.New("extract the entire Bellwater ZIP before playing")
		}
	}
	fmt.Println("Bellwater", version)
	save := filepath.Join(profile, "Bellwater", "village.db")
	if err := backup(server, save, version); err != nil {
		return err
	}
	// Ctrl+C also reaches the child through the shared Windows console.
	// Let Village finish closing its database before this wrapper returns.
	interrupt := make(chan os.Signal, 1)
	signal.Notify(interrupt, os.Interrupt)
	defer signal.Stop(interrupt)
	host := exec.Command(server, "-port", "18787", "-save", save)
	host.Dir = folder
	output, err := host.StderrPipe()
	if err != nil {
		return err
	}
	if err := host.Start(); err != nil {
		return err
	}
	log := bufio.NewReader(output)
	line, err := log.ReadString('\n')
	fmt.Fprint(os.Stderr, line)
	// Village emits this line only after opening its database. A busy port or
	// a locked save produces a different line and must never open the client.
	if err != nil || !strings.HasSuffix(strings.TrimSpace(line), "Bellwater listening on "+endpoint) {
		_ = host.Process.Kill()
		_ = host.Wait()
		return errors.New("could not start this village. Close any older village console with Ctrl+C and try again")
	}
	game := exec.Command(client, "--", "--title", "--url="+endpoint)
	game.Dir = folder
	if err := game.Start(); err != nil {
		_ = host.Process.Kill()
		_ = host.Wait()
		return err
	}
	_ = game.Process.Release()
	fmt.Println("Keep this console open. After leaving the game, press Ctrl+C here to stop the village.")
	_, _ = io.Copy(os.Stderr, log)
	return host.Wait()
}

// Keep a single pre-launch copy for this package. The server's offline copy
// command checks the source under a read lock and refuses to replace any file.
func backup(server, save, version string) error {
	if _, err := os.Lstat(save); os.IsNotExist(err) {
		return nil
	} else if err != nil {
		return err
	}
	copyPath := filepath.Join(filepath.Dir(save), "before-"+version+".db")
	info, err := os.Lstat(copyPath)
	if err == nil {
		if !info.Mode().IsRegular() || info.Size() == 0 {
			return errors.New("unexpected backup path. Check " + copyPath)
		}
		return nil
	}
	if !os.IsNotExist(err) {
		return err
	}
	copyCmd := exec.Command(server, "-save", save, "-copy-save", copyPath)
	copyCmd.Stderr = os.Stderr
	if err := copyCmd.Run(); err != nil {
		return errors.New("could not back up the village. Close any older village with Ctrl+C, then retry")
	}
	fmt.Println("Saved a backup in", copyPath)
	return nil
}
