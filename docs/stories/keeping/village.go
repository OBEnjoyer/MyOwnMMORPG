package keeping

import (
	"errors"
	"maps"
)

// Village is a small stand-in for the server hub: one durable save, the
// live connections, and a commit that may fail. Every request runs
// against the live copy, and the durable part is committed before the
// live copy changes, as the server does before it acknowledges.
type Village struct {
	Story  Story
	World  World
	Commit func(map[string]Character) error

	saved  map[string]Character
	online map[string]Character
}

var ErrOffline = errors.New("not connected")

func NewVillage(s Story) *Village {
	return &Village{Story: s, saved: map[string]Character{}, online: map[string]Character{}}
}

// durable drops transient state, as a JSON save would.
func durable(c Character) Character {
	c = c.clone()
	c.Work, c.Talking = nil, ""
	return c
}

func cloneSave(save map[string]Character) map[string]Character {
	out := make(map[string]Character, len(save))
	for k, c := range save {
		out[k] = durable(c)
	}
	return out
}

// Join resumes a saved character, or creates one at spawn.
func (v *Village) Join(name string, xp map[string]int) (Character, error) {
	if c, ok := v.online[name]; ok {
		return c, nil
	}
	c, ok := v.saved[name]
	if !ok {
		c = Character{Name: name, Tile: v.Story.Fixture.Spawn, XP: maps.Clone(xp)}
		if err := v.commit(name, c); err != nil {
			return Character{}, err
		}
	}
	c = durable(c)
	v.online[name] = c
	return c, nil
}

// Leave drops the connection. Unfinished work and conversations vanish.
func (v *Village) Leave(name string) { delete(v.online, name) }

func (v *Village) commit(name string, c Character) error {
	next := cloneSave(v.saved)
	next[name] = durable(c)
	if v.Commit != nil {
		if err := v.Commit(next); err != nil {
			return err
		}
	}
	v.saved = next
	return nil
}

// Do runs one request for a connected character. A durable change is
// committed first. If that fails, both the save and the live copy stay
// exactly as they were.
func (v *Village) Do(name string, request func(Character) (Character, error)) (Character, error) {
	c, ok := v.online[name]
	if !ok {
		return Character{}, ErrOffline
	}
	next, err := request(c)
	if err != nil {
		return c, err
	}
	if !sameDurable(durable(c), durable(next)) {
		if err := v.commit(name, next); err != nil {
			return c, err
		}
	}
	v.online[name] = next
	return next, nil
}

func sameDurable(a, b Character) bool {
	if a.Tile != b.Tile || !maps.Equal(a.XP, b.XP) || (a.Keeping == nil) != (b.Keeping == nil) {
		return false
	}
	return a.Keeping == nil || a.Keeping.Status == b.Keeping.Status && maps.Equal(a.Keeping.Counts, b.Keeping.Counts)
}

// Saved returns a copy of the durable record.
func (v *Village) Saved(name string) (Character, bool) {
	c, ok := v.saved[name]
	return durable(c), ok
}

// Backup copies the stopped save. Restore replaces the save with a backup
// and disconnects everyone, as a server restart would.
func (v *Village) Backup() map[string]Character { return cloneSave(v.saved) }

func (v *Village) Restore(backup map[string]Character) {
	v.saved = cloneSave(backup)
	v.online = map[string]Character{}
}

// Restart keeps the save and drops every connection.
func (v *Village) Restart() { v.online = map[string]Character{} }
