package main

import (
	"errors"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// Called with the world lock held. The quota follows the identity across
// reconnects and is bounded by the village's character limit.
func (h *hub) chat(k string, cmd game.Command, now time.Time) error {
	at := h.chatTimes[k]
	for len(at) > 0 && now.Sub(at[0]) >= 5*time.Second {
		at = at[1:]
	}
	if len(at) >= 4 {
		return errors.New("Wait a moment before chatting again.")
	}
	msg, recipients, err := h.world.Chat(k, cmd.Channel, cmd.Text)
	if err != nil {
		return err
	}
	h.chatTimes[k] = append(at, now)
	for _, name := range recipients {
		p := h.online[name]
		// A slow chat recipient must not lose their gameplay connection
		// because another villager filled their queue with messages.
		if len(p.out) < cap(p.out)-2 {
			p.send(msg)
		}
	}
	return nil
}
