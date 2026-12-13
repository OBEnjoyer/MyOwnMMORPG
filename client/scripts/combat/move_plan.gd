extends RefCounted
## What each move commits you to, as the server resolves it (monster.go):
## a sent move resolves on the next tick and sets recovery, which then falls
## by one each tick. A Ward is accepted only with recovery 0, during the
## warning, and must resolve no later than the tick the pulse lands.

const RECOVERY := {"quick": 2, "power": 5, "spark": 3, "ward": 1}
const TICK_SECONDS := 0.25


## True when starting this move now would still leave time to raise a Ward
## before the next pulse lands: recovery <= pulse_in - 2.
static func can_ward_after(move: String, m: Dictionary) -> bool:
	if m.get("guarding", false) or int(m.get("pulse_in", 0)) <= 0:
		return true
	return int(RECOVERY.get(move, 0)) <= int(m.pulse_in) - 2


## The share of the last move's recovery still to run, eased between ticks
## for display only (0 ready, 1 just started). since is seconds since the
## snapshot arrived; the server's recovery count stays authoritative.
static func sweep(m: Dictionary, last_move: String, since: float) -> float:
	var left := float(m.get("recovery", 0))
	if left <= 0.0:
		return 0.0
	var full := float(maxi(int(RECOVERY.get(last_move, 0)), int(left)))
	# Never ease past the next server tick: the icon stays shaded until the
	# snapshot that actually frees it.
	return clampf((left - since / TICK_SECONDS) / full, maxf((left - 1.0) / full, 0.05), 1.0)


## The warning is open: a Ward sent now is accepted.
static func ward_open(m: Dictionary) -> bool:
	var p := int(m.get("pulse_in", 0))
	return p > 0 and p <= int(m.get("guard_steps", 0)) and not m.get("guarding", false)
