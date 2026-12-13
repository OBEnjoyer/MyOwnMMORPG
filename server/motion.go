package main

import (
	"bytes"
	"encoding/json"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// The writer processes preference changes in its normal FIFO. No other
// goroutine or connection can see this baseline, including after a relog.
type motionMode bool

type motionFrame struct {
	Type    string        `json:"type"`
	Version int           `json:"v"`
	You     string        `json:"you"`
	Base    uint64        `json:"base"`
	Tick    uint64        `json:"tick"`
	Players []game.Player `json:"players"`
	World   game.Sky      `json:"world"`
}

type motionStream struct {
	enabled  bool
	previous uint64
	lastFull uint64
	stable   []byte
}

func (s *motionStream) packet(state game.State) any {
	if !s.enabled || !state.MotionSupported {
		s.stable = nil
		return state
	}
	// Compare the entire remaining wire representation. If a new field is
	// added, a change to it automatically forces a full update. In particular,
	// an omitted event, exchange or receipt must remove it on the client.
	rest := state
	rest.Tick, rest.Players, rest.World = 0, nil, game.Sky{}
	data, err := json.Marshal(rest)
	if err != nil {
		s.stable = nil
		return state
	}
	base := s.previous
	s.previous = state.Tick
	if state.Tick > base && state.Tick == base+1 && state.Tick-s.lastFull < 40 && bytes.Equal(s.stable, data) {
		return motionFrame{Type: "motion", Version: state.Version, You: state.You, Base: base, Tick: state.Tick, Players: state.Players, World: state.World}
	}
	s.stable = data
	s.lastFull = state.Tick
	return state
}
