package game

import (
	"errors"
	"time"
)

type Part struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	Contributor string `json:"contributor"`
}

type Project struct {
	Tile
	ID       string `json:"id"`
	Name     string `json:"name"`
	Parts    []Part `json:"parts"`
	Complete bool   `json:"complete"`
	Perk     string `json:"perk"`
}

const fittingSteps = 4

var landing = Tile{14, 8}
var parts = []Part{
	{ID: "board", Name: "Alder board"},
	{ID: "rivets", Name: "Copper rivets"},
	{ID: "bellwork", Name: "Restored bell fitting"},
	{ID: "chime", Name: "Reed chime"},
}

func (b *Inventory) part(id string) *int {
	for _, part := range parts {
		if id == part.ID {
			return b.stack(id)
		}
	}
	return nil
}

func (s Save) project() Project {
	p := Project{Tile: landing, ID: "ferry_bell", Name: "The ferry bell", Complete: len(s.Contributors) == len(parts),
		Perk: "New resource cooldowns last six seconds for everyone."}
	for _, part := range parts {
		if k := s.Contributors[part.ID]; k != "" {
			part.Contributor = s.Slots[k].Name
		}
		p.Parts = append(p.Parts, part)
	}
	return p
}

func (s Save) regrowth() time.Duration {
	if len(s.Contributors) == len(parts) {
		return Regrowth - 2*time.Second
	}
	return Regrowth
}

func (s Save) checkPart(c Character, id string) error {
	n := c.Inventory.part(id)
	if n == nil {
		return errors.New("The bell does not use this item.")
	}
	if s.Contributors[id] != "" {
		return errors.New("This part has already been fitted.")
	}
	if *n < 1 {
		return errors.New("You need this item in your satchel.")
	}
	return nil
}

// The staged village owns both the ledger and the character. A second
// delivery in this step sees the first reservation before any other debit.
func (s Save) deliver(k, id string, c *Character) error {
	if c.Tile != landing {
		return errors.New("Bring the part to the landing.")
	}
	if err := s.checkPart(*c, id); err != nil {
		return err
	}
	*c.Inventory.part(id)--
	s.Contributors[id] = k
	return nil
}

func (s Save) validateParts() error {
	if s.Contributors == nil {
		return errors.New("missing village project")
	}
	for id, k := range s.Contributors {
		owner, ok := s.Slots[k]
		if !ok || owner.Inventory.part(id) == nil {
			return errors.New("invalid project contribution")
		}
	}
	return nil
}
