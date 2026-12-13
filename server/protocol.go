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
func parseFields(data []byte) (map[string]any, error) {
	if !utf8.Valid(data) {
		return nil, invalid
	}
	d := json.NewDecoder(bytes.NewReader(data))
	if t, err := d.Token(); err != nil || t != json.Delim('{') {
		return nil, invalid
	}
	fields := map[string]any{}
	for d.More() {
		k, err := d.Token()
		if err != nil {
			return nil, invalid
		}
		key, ok := k.(string)
		if _, dup := fields[key]; !ok || dup {
			return nil, invalid
		}
		value, err := d.Token()
		if err != nil {
			return nil, invalid
		}
		if _, nested := value.(json.Delim); nested {
			return nil, invalid
		}
		fields[key] = value
	}
	if t, err := d.Token(); err != nil || t != json.Delim('}') {
		return nil, invalid
	}
	if _, err := d.Token(); err != io.EOF {
		return nil, invalid
	}
	return fields, nil
}

func decode(data []byte) (game.Command, error) {
	var cmd game.Command
	fields, err := parseFields(data)
	if err != nil {
		return cmd, err
	}
	cmd.Type, _ = fields["type"].(string)
	switch cmd.Type {
	case "exchange_join", "exchange_cancel":
		cmd.Token, _ = fields["token"].(string)
		if len(fields) != 2 || len(cmd.Token) == 0 || len(cmd.Token) > 64 {
			return cmd, invalid
		}
	case "deposit", "withdraw", "deposit_all", "exchange_offer", "exchange_confirm":
		size := 4
		if cmd.Type == "exchange_offer" || cmd.Type == "exchange_confirm" {
			cmd.Token, _ = fields["token"].(string)
			if len(cmd.Token) == 0 || len(cmd.Token) > 64 {
				return cmd, invalid
			}
			size++
		}
		rev, ok := fields["revision"].(float64)
		if !ok || rev < 0 || rev > game.MaxBankRevision || math.Trunc(rev) != rev {
			return cmd, invalid
		}
		cmd.Revision = int(rev)
		if cmd.Type == "deposit_all" || cmd.Type == "exchange_confirm" {
			if len(fields) != size-2 {
				return cmd, invalid
			}
			break
		}
		n, ok := fields["count"].(float64)
		cmd.ID, _ = fields["id"].(string)
		if len(fields) != size || !ok || n < 1 || n > game.MaxStack || n != math.Trunc(n) || !game.ValidName(cmd.ID) {
			return cmd, invalid
		}
		cmd.Count = int(n)
	case "chat":
		cmd.Channel, _ = fields["channel"].(string)
		cmd.Text, _ = fields["text"].(string)
		if len(fields) != 3 || cmd.Channel == "" || cmd.Text == "" {
			return cmd, invalid
		}
	case "friend_add", "friend_remove", "exchange_invite":
		cmd.ID, _ = fields["name"].(string)
		if len(fields) != 2 || !game.ValidName(cmd.ID) {
			return cmd, invalid
		}
	case "hello", "gather", "craft", "equip", "unequip", "challenge", "fish", "forage", "accept", "complete", "contribute", "engage", "technique", "event_accept", "event_dismiss", "buy", "sell", "buy_dye", "wear_dye":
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
	case "run", "motion":
		enabled, ok := fields["enabled"].(bool)
		if len(fields) != 2 || !ok {
			return cmd, invalid
		}
		cmd.Enabled = enabled
	case "step":
		x, okX := fields["dx"].(float64)
		y, okY := fields["dy"].(float64)
		if len(fields) != 3 || !okX || !okY || math.Abs(x) > 1 || math.Abs(y) > 1 || x != math.Trunc(x) || y != math.Trunc(y) {
			return cmd, invalid
		}
		cmd.Tile = game.Tile{X: int(x), Y: int(y)}
		if !cmd.Tile.Cardinal() {
			return cmd, invalid
		}
	case "move":
		x, okX := fields["x"].(float64)
		y, okY := fields["y"].(float64)
		if len(fields) != 3 || !okX || !okY || x < 0 || y < 0 || x >= game.Width || y >= game.Height || math.Trunc(x) != x || math.Trunc(y) != y {
			return cmd, invalid
		}
		cmd.Tile = game.Tile{X: int(x), Y: int(y)}
		if !cmd.Tile.InBounds() {
			return cmd, invalid
		}
	default:
		return cmd, invalid
	}
	return cmd, nil
}
