package main

import (
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"
)

// Copies of the test executable stand in for the packaged processes. These
// checks open no network ports and never read a player's Windows profile.
func TestMain(m *testing.M) {
	if os.Getenv("BELLWATER_STUB_VILLAGE") == "yes" {
		switch filepath.Base(os.Args[0]) {
		case "Village.exe":
			if len(os.Args) == 5 && os.Args[3] == "-copy-save" {
				if err := os.WriteFile(os.Args[4], []byte("backup"), 0600); err != nil {
					os.Exit(2)
				}
				return
			}
			if os.Getenv("BELLWATER_STUB_BUSY") == "yes" {
				fmt.Fprintln(os.Stderr, "port already in use")
				os.Exit(1)
			}
			fmt.Fprintln(os.Stderr, "Bellwater listening on "+endpoint)
			for i := 0; i < 300; i++ {
				if _, err := os.Stat("joined"); err == nil {
					return
				}
				time.Sleep(10 * time.Millisecond)
			}
			os.Exit(3)
		case "Bellwater.exe":
			if !slices.Equal(os.Args[1:], []string{"--", "--title", "--url=" + endpoint}) {
				os.Exit(4)
			}
			if err := os.WriteFile("joined", []byte("ok"), 0600); err != nil {
				os.Exit(5)
			}
			return
		}
	}
	os.Exit(m.Run())
}

func TestStartOnlyOwnVillage(t *testing.T) {
	t.Setenv("BELLWATER_STUB_VILLAGE", "yes")
	t.Setenv("BELLWATER_STUB_BUSY", "yes")
	place := t.TempDir()
	parent, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	image, err := os.ReadFile(parent)
	if err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"Village.exe", "Bellwater.exe", "Bellwater.pck"} {
		if err := os.WriteFile(filepath.Join(place, name), image, 0700); err != nil {
			t.Fatal(err)
		}
	}
	if run(place, place, "1234abcd") == nil {
		t.Fatal("busy listener reported success")
	}
	if _, err := os.Stat(filepath.Join(place, "joined")); !os.IsNotExist(err) {
		t.Fatal("client opened on port conflict")
	}
	profile := filepath.Join(place, "Bellwater")
	if err := os.Mkdir(profile, 0700); err != nil {
		t.Fatal(err)
	}
	save := filepath.Join(profile, "village.db")
	if err := os.WriteFile(save, []byte("existing"), 0600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("BELLWATER_STUB_BUSY", "no")
	if err := run(place, place, "1234abcd"); err != nil {
		t.Fatal(err)
	}
	original, err := os.ReadFile(save)
	if err != nil || string(original) != "existing" {
		t.Fatal("original changed")
	}
	path := filepath.Join(profile, "before-1234abcd.db")
	if data, err := os.ReadFile(path); err != nil || string(data) != "backup" {
		t.Fatal("missing backup")
	}
	if err := backup("must not run", save, "1234abcd"); err != nil {
		t.Fatal("attempted to replace backup", err)
	}
}
