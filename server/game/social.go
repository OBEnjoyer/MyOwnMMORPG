package game

import (
	"errors"
	"fmt"
	"maps"
	"slices"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"
)

const MaxFriends = 50

// Store normalized slot keys. Only the owner receives the display names.
func (s Save) validateFriends() error {
	if s.Friends == nil {
		return errors.New("missing friend lists")
	}
	for owner, list := range s.Friends {
		if _, ok := s.Slots[owner]; !ok || len(list) == 0 || len(list) > MaxFriends {
			return errors.New("invalid friend list")
		}
		for i, k := range list {
			if _, ok := s.Slots[k]; !ok || k == owner || (i > 0 && list[i-1] >= k) {
				return errors.New("invalid friend")
			}
		}
	}
	return nil
}

func (s Save) friendsOf(owner string) []string {
	out := make([]string, 0, len(s.Friends[owner]))
	for _, k := range s.Friends[owner] {
		out = append(out, s.Slots[k].Name)
	}
	return out
}

// The UI offers Undo for eight seconds. Allow two more for the round
// trip. Only a committed removal in this session can restore an absent
// friend. An arbitrary offline name must never reveal a registration.
type friendRemoval struct {
	key string
	at  time.Time
}

func (r friendRemoval) recent(now time.Time) bool {
	return !now.Before(r.at) && now.Sub(r.at) < 10*time.Second
}

func (w *World) friend(owner, name string, add bool, now time.Time) error {
	if !ValidName(name) {
		return errors.New("Choose a valid villager name.")
	}
	k := strings.ToLower(name)
	if owner == k {
		return errors.New("Choose another villager.")
	}
	list := w.save.Friends[owner]
	i, found := slices.BinarySearch(list, k)
	if found == add {
		return nil
	}
	if add {
		undo := w.removed[owner]
		if _, online := w.active[k]; !online && (undo.key != k || !undo.recent(now)) {
			return errors.New("Add villagers while they are here.")
		}
		if len(list) >= MaxFriends {
			return errors.New("Your friend list is full.")
		}
		list = slices.Insert(slices.Clone(list), i, k)
	} else {
		list = slices.Delete(slices.Clone(list), i, i+1)
	}
	next := w.save
	next.Friends = maps.Clone(w.save.Friends)
	if len(list) == 0 {
		delete(next.Friends, owner)
	} else {
		next.Friends[owner] = list
	}
	if err := w.commit(next); err != nil {
		return fmt.Errorf("%w: %w", ErrStorage, err)
	}
	w.save = next
	if !add {
		w.removed[owner] = friendRemoval{key: k, at: now}
	} else if w.removed[owner].key == k {
		delete(w.removed, owner)
	}
	return nil
}

type Message struct {
	Type    string `json:"type"`
	Channel string `json:"channel"`
	From    string `json:"from"`
	Text    string `json:"text"`
	Tick    uint64 `json:"tick"`
}

// Delivery is determined from current server positions. Chat has no history
// and is never stored with a character or replayed on connection.
func (w *World) Chat(sender, channel, body string) (Message, []string, error) {
	// Keep accepting the original server spelling. The client labels the
	// global channel "World" and expects a single spelling on receipt.
	if channel == "world" {
		channel = "global"
	}
	if _, ok := w.active[sender]; !ok || (channel != "local" && channel != "global") {
		return Message{}, nil, errors.New("Choose local or world chat.")
	}
	if !utf8.ValidString(body) || utf8.RuneCountInString(body) > 160 || strings.TrimSpace(body) == "" ||
		strings.IndexFunc(body, func(r rune) bool {
			return !unicode.IsPrint(r)
		}) >= 0 {
		return Message{}, nil, errors.New("Use one line of plain text, up to 160 characters.")
	}
	from := w.save.Slots[sender]
	message := Message{"chat", channel, from.Name, strings.TrimSpace(body), w.tick}
	to := make([]string, 0, len(w.active))
	for k := range w.active {
		other := w.save.Slots[k]
		dx := max(from.X, other.X) - min(from.X, other.X)
		dy := max(from.Y, other.Y) - min(from.Y, other.Y)
		if channel == "global" || dx+dy <= 6 {
			to = append(to, k)
		}
	}
	return message, to, nil
}
