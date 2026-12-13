package game

import (
	"bytes"
	"encoding/json"
	"testing"
)

func TestMonsterPulsePreview(t *testing.T) {
	w := memory(t)
	fern, milo := enter(t, w, "Fern"), enter(t, w, "Milo")
	c := w.save.Slots[fern]
	c.Shield = "bracken_guard"
	w.save.Slots[fern] = c
	check := func(hp, damage int, guarding, ready bool) {
		t.Helper()
		for _, viewer := range []string{fern, milo} {
			m := w.Snapshot(viewer, epoch).Monsters[1]
			frame, err := json.Marshal(m)
			if err != nil || bytes.Contains(frame, []byte(`"pulse_damage"`)) != (damage > 0) {
				t.Fatal("unexpected pulse field", string(frame), err)
			}
			if m.PlayerHP != hp || m.PulseDamage != damage || m.Guarding != guarding ||
				m.GuardReady != ready || (m.Phase == "duel") != (damage > 0) {
				t.Fatal("pulse forecast differs from the fighter's protection", viewer, m)
			}
		}
	}
	check(0, 0, false, false)
	engage(t, w, fern, "mire")
	check(12, 3, false, true)
	steps(t, w, 5)
	issue(t, w, fern, "technique", "ward")
	steps(t, w, 1)
	check(12, 3, true, true)
	steps(t, w, 2)
	check(12, 3, false, true)
	steps(t, w, 8)
	check(9, 5, false, false)
	steps(t, w, 8)
	check(4, 5, false, false)
	steps(t, w, 8)
	check(0, 0, false, false)
	hits := w.Snapshot(milo, epoch).Impacts
	if len(hits) != 1 || !hits[0].Final || hits[0].Amount != 4 || hits[0].Absorbed != 0 {
		t.Fatal("overkill must clip the hit, not the preview", hits)
	}
}
