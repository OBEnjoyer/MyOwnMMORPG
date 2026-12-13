package main

import (
	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	"testing"
)

func TestDecode(t *testing.T) {
	for _, s := range []string{
		`{}`, `123`, `null`, `[]`, `{"type":"move"}`, `{"type":"move","x":1.1,"y":0}`,
		`{"type":"move","x":0,"y":-1}`, `{"type":"move","x":21,"y":0}`, `{"type":"move","x":"1","y":2}`,
		`{"type":"hello","name":"a","xp":1}`, `{"type":"hello","name":null}`, `{"type":"gather","id":{}}`,
		`{"type":"stop","type":"stop"}`, `{"type":"stop"}{}`, `{"type":"gather","id":"t1","name":"Bea"}`,
		`{"type":"stop"}x`, `{"type":"move","x":1e999,"y":0}`, `{"type":"stop"`, `{"type":"give"}`,
	} {
		if _, err := decode([]byte(s)); err == nil {
			t.Fatal(s)
		}
	}
	cmd, err := decode([]byte(`{"type":"move","x":0.0,"y":16}`))
	if err != nil || cmd.Tile != (game.Tile{X: 0, Y: 16}) {
		t.Fatal(cmd, err)
	}
}

func FuzzDecode(f *testing.F) {
	for _, s := range []string{`{"type":"hello","name":"Fern"}`, `{"type":"move","x":0,"y":9}`, `{"type":"gather","id":"r1"}`, `{"type":"stop"}`, `[]`} {
		f.Add([]byte(s))
	}
	f.Fuzz(func(t *testing.T, p []byte) {
		if len(p) > 512 {
			return
		}
		cmd, err := decode(p)
		if err == nil && cmd.Type == "move" && (cmd.X < 0 || cmd.X >= game.Width || cmd.Y < 0 || cmd.Y >= game.Height) {
			t.Fatal(cmd)
		}
	})
}
