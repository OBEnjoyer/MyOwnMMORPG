package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"math"
	"unicode/utf8"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

type problem struct {
	Type    string `json:"type"`
	Code    string `json:"code"`
	Message string `json:"message"`
}

var invalid = errors.New("Invalid command.")

// Only flat objects are valid. Tokens keep duplicate keys visible and
// accommodate integral JSON numbers emitted as floats by game clients.
func decode(data []byte) (game.Command, error) {
	var cmd game.Command
	if !utf8.Valid(data) {
		return cmd, invalid
	}
	d := json.NewDecoder(bytes.NewReader(data))
	if t, err := d.Token(); err != nil || t != json.Delim('{') {
		return cmd, invalid
	}
	fields := map[string]any{}
	for d.More() {
		k, err := d.Token()
		if err != nil {
			return cmd, invalid
		}
		key, ok := k.(string)
		if _, dup := fields[key]; !ok || dup {
			return cmd, invalid
		}
		value, err := d.Token()
		if err != nil {
			return cmd, invalid
		}
		fields[key] = value
	}
	if t, err := d.Token(); err != nil || t != json.Delim('}') {
		return cmd, invalid
	}
	if _, err := d.Token(); err != io.EOF {
		return cmd, invalid
	}
	cmd.Type, _ = fields["type"].(string)
	switch cmd.Type {
	case "hello", "gather", "craft", "equip", "unequip", "challenge", "fish", "forage", "accept", "complete", "contribute", "engage", "technique":
		field := "id"
		if cmd.Type == "hello" {
			field = "name"
		}
		cmd.ID, _ = fields[field].(string)
		if len(fields) != 2 || cmd.ID == "" {
			return cmd, invalid
		}
	case "stop", "guard":
		if len(fields) != 1 {
			return cmd, invalid
		}
	case "move":
		x, okX := fields["x"].(float64)
		y, okY := fields["y"].(float64)
		if len(fields) != 3 || !okX || !okY || x < 0 || y < 0 || x >= game.Width || y >= game.Height || math.Trunc(x) != x || math.Trunc(y) != y {
			return cmd, invalid
		}
		cmd.Tile = game.Tile{X: int(x), Y: int(y)}
	default:
		return cmd, invalid
	}
	return cmd, nil
}
