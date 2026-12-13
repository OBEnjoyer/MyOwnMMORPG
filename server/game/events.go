package game

import (
	"errors"
	"fmt"
	"maps"
	"math/rand/v2"
	"slices"
	"strconv"
)

// Only the character owning the offer sees it. The selected reward is
// persisted with the harvest so a reconnect cannot reroll the outcome.
type Happenings struct {
	Practice int    `json:"practice"`
	Sequence uint64 `json:"sequence"`
	Story    string `json:"story,omitempty"`
	Item     string `json:"item,omitempty"`
}

type Event struct {
	ID     string `json:"id"`
	Title  string `json:"title"`
	Text   string `json:"text"`
	Reward string `json:"reward"`
}

var happenings = []struct{ id, title, text string }{
	{"float", "A knot in the reeds", "A ferryman's painted float has snagged in the reeds. Free it for him?"},
	{"pennant", "A runaway pennant", "A gust lifts the ferry pennant off its hook. Catch it for the bell keeper?"},
	{"parcel", "The wrong landing", "A courier has a parcel for the old mill. Point out the right trail?"},
}

var eventItems = []string{"wood", "ore", "fish", "herbs"}

func (e Happenings) offer() *Event {
	for _, story := range happenings {
		if e.Story == story.id {
			return &Event{
				ID:    e.Story + "_" + strconv.FormatUint(e.Sequence, 10),
				Title: story.title, Text: story.text, Reward: "One surprise village supply",
			}
		}
	}
	return nil
}

func (e Happenings) valid() bool {
	if e.Story == "" {
		return e.Practice >= 0 && e.Practice < 7 && e.Item == ""
	}
	return e.Practice == 0 && e.Sequence > 0 && e.offer() != nil && slices.Contains(eventItems, e.Item)
}

func (w *World) rollEvent(e *Happenings) {
	if e.Story != "" {
		return
	}
	e.Practice++
	roll := w.roll
	if roll == nil {
		roll = rand.IntN
	}
	if e.Practice < 3 || (e.Practice < 7 && roll(4) != 0) {
		return
	}
	e.Practice = 0
	e.Sequence++
	e.Story = happenings[roll(len(happenings))].id
	e.Item = eventItems[roll(len(eventItems))]
}

func (w *World) resolveEvent(k string, cmd Command) error {
	c := w.save.Slots[k]
	ev := c.Happenings.offer()
	if ev == nil || ev.ID != cmd.ID {
		return errors.New("That opportunity has passed.")
	}
	if cmd.Type == "event_accept" {
		n := c.Inventory.stack(c.Happenings.Item)
		if n == nil || *n >= MaxStack {
			return errors.New("Make room for the gift or dismiss the event.")
		}
		*n++
	}
	c.Happenings.Story = ""
	c.Happenings.Item = ""
	return w.saveCharacter(k, c)
}

func (w *World) saveCharacter(k string, c Character) error {
	next := w.save
	next.Slots = maps.Clone(w.save.Slots)
	next.Slots[k] = c
	if err := w.commit(next); err != nil {
		return fmt.Errorf("%w: %w", ErrStorage, err)
	}
	w.save = next
	return nil
}
