class_name CombatMotion
extends RefCounted
## Original full-body combat motion for the four server techniques.
##
## CharacterView asks for one pose a frame. A pose is a set of named joint
## channels in the same units CharacterView already uses (radians for joints,
## metres for the pelvis and planted feet). Each move is authored pose to
## pose as offsets from a fighting stance, so every move starts from and
## settles back into the stance, and an interrupted move simply blends from
## wherever the body is. Nothing here decides a hit: the server confirms the
## move first, and the encounter panel shows its effect.

## Seconds from the server-confirmed move to its visible contact, release
## (Spark) or brace (Ward). Combat can line up hit splashes with these.
const CONTACT := {"quick": 0.15, "power": 0.40, "spark": 0.34, "ward": 0.09}
## Seconds until the body is back in its stance. Each fits inside the move's
## server recovery (Quick 2, Power 5, Spark 3 ticks of 250 ms).
const LENGTH := {"quick": 0.5, "power": 1.25, "spark": 0.75}
const WARD_IN := 0.09   # brace time once the server reports the Ward
const WARD_OUT := 0.42  # absorb, then lower the guard
const BLEND := 0.12     # a move that cuts into another crossfades this long

const CHANNELS := [
	"right", "left", "bend_r", "bend_l", "roll_r", "roll_l", "wrist", "wrist_l", "aim",
	"twist", "lean", "nod", "reach", "crouch", "sink", "shift_z", "shift_x", "hip_yaw",
	"foot_r", "foot_l", "lift_r", "lift_l",
]

## Fighting stance: left foot leading, hips turned a little away, fists up.
## roll_r > 0 and roll_l < 0 draw each arm in across the body.
const READY := {
	"hand": {
		"right": -0.55, "bend_r": -1.65, "roll_r": 0.10, "wrist": 0.15,
		"left": -0.85, "bend_l": -1.45, "roll_l": -0.08, "wrist_l": 0.15,
		"aim": -1.25, "twist": -0.10, "lean": 0.12, "nod": 0.06, "reach": 0.14,
		"crouch": 0.30, "sink": 0.03, "shift_z": 0.0, "shift_x": 0.0, "hip_yaw": -0.22,
		"foot_r": -0.13, "foot_l": 0.15, "lift_r": 0.0, "lift_l": 0.0,
	},
	# Blade held forward and up from a level forearm.
	"blade": {"right": -0.75, "bend_r": -0.95, "wrist": -0.75},
	# Staff leaning toward the foe, the left hand ready on the shaft.
	"staff": {"right": -0.45, "bend_r": -1.25, "aim": -1.15, "left": -0.75, "bend_l": -1.35, "roll_l": -0.30, "wrist_l": 0.25},
}
## A buckler on the left forearm is carried forward as a lead guard.
const SHIELD_READY := {"left": -0.95, "bend_l": -1.35, "roll_l": -0.12}

## The Ward brace: chin tucked, weight dropped onto a rear foot that steps
## back, forearms closed in front of the face (or the gear between).
const WARD := {
	"hand": {
		"right": -1.15, "bend_r": -2.05, "roll_r": 0.38, "wrist": 0.2,
		"left": -1.2, "bend_l": -2.0, "roll_l": -0.38, "wrist_l": 0.2,
		"reach": 0.38, "lean": 0.16, "nod": 0.16, "twist": 0.0, "hip_yaw": -0.08,
		"sink": 0.075, "shift_z": -0.05, "foot_r": -0.2, "crouch": 0.42,
	},
	"shield": {"left": -1.35, "bend_l": -1.25, "roll_l": -0.32, "right": -0.45, "bend_r": -1.55, "roll_r": 0.1, "reach": 0.2},
	"blade": {"right": -0.7, "bend_r": -1.0, "wrist": -1.5, "left": -0.9, "bend_l": -1.7, "roll_l": -0.35, "reach": 0.25},
	"staff": {"aim": -1.57, "right": -0.9, "bend_r": -0.85, "left": -1.0, "bend_l": -1.15, "roll_l": -0.4, "wrist_l": 0.2, "reach": 0.25},
}
## After the Ward: the body gives a little to the absorbed pulse, then settles.
const ABSORB := {
	"shift_z": [0.0, 0.0, 0.06, -0.05, 0.42, 0.0],
	"sink": [0.0, 0.0, 0.06, 0.03, 0.42, 0.0],
	"lean": [0.0, 0.0, 0.06, -0.08, 0.42, 0.0],
	"nod": [0.0, 0.0, 0.06, 0.06, 0.42, 0.0],
}

## Keys are [seconds, offset, seconds, offset, ...] from the stance; each
## track ends at 0 so the stance returns. A variant overrides whole tracks.
const MOVES := {
	# Quick: a short cross. The lead foot slides forward, the hips snap
	# round ahead of the shoulders, the rear hand drives straight out while
	# the lead hand draws back to the ribs.
	"quick": {
		"hand": {
			"foot_l": [0.0, 0.0, 0.07, -0.02, 0.15, 0.16, 0.26, 0.16, 0.5, 0.0],
			"lift_l": [0.0, 0.0, 0.10, 0.04, 0.15, 0.0, 0.5, 0.0],
			"shift_z": [0.0, 0.0, 0.07, -0.03, 0.15, 0.13, 0.26, 0.11, 0.5, 0.0],
			"sink": [0.0, 0.0, 0.07, 0.01, 0.15, 0.035, 0.26, 0.02, 0.5, 0.0],
			"hip_yaw": [0.0, 0.0, 0.07, -0.08, 0.14, 0.30, 0.26, 0.24, 0.5, 0.0],
			"twist": [0.0, 0.0, 0.07, -0.15, 0.15, 0.42, 0.26, 0.34, 0.5, 0.0],
			"lean": [0.0, 0.0, 0.07, -0.03, 0.15, 0.16, 0.26, 0.12, 0.5, 0.0],
			"right": [0.0, 0.0, 0.07, 0.10, 0.15, -0.95, 0.26, -0.85, 0.5, 0.0],
			"bend_r": [0.0, 0.0, 0.07, -0.10, 0.15, 1.43, 0.26, 1.25, 0.5, 0.0],
			"roll_r": [0.0, 0.0, 0.15, 0.08, 0.5, 0.0],
			"wrist": [0.0, 0.0, 0.15, -0.12, 0.5, 0.0],
			"left": [0.0, 0.0, 0.15, 0.40, 0.28, 0.32, 0.5, 0.0],
			"bend_l": [0.0, 0.0, 0.15, -0.45, 0.28, -0.38, 0.5, 0.0],
			"nod": [0.0, 0.0, 0.07, 0.04, 0.15, -0.02, 0.5, 0.0],
		},
		# The blade straightens into a thrust past the extended arm.
		"blade": {
			"right": [0.0, 0.0, 0.07, 0.08, 0.15, -0.70, 0.26, -0.62, 0.5, 0.0],
			"bend_r": [0.0, 0.0, 0.07, -0.08, 0.15, 0.85, 0.26, 0.75, 0.5, 0.0],
			"wrist": [0.0, 0.0, 0.15, 0.70, 0.26, 0.6, 0.5, 0.0],
		},
		# A two-handed jab: the shaft levels at the foe, the left hand pushing.
		"staff": {
			"right": [0.0, 0.0, 0.07, 0.08, 0.15, -0.75, 0.26, -0.68, 0.5, 0.0],
			"bend_r": [0.0, 0.0, 0.07, -0.08, 0.15, 0.80, 0.26, 0.70, 0.5, 0.0],
			"aim": [0.0, 0.0, 0.07, -0.15, 0.15, 1.0, 0.26, 0.9, 0.5, 0.0],
			"left": [0.0, 0.0, 0.15, -0.35, 0.26, -0.3, 0.5, 0.0],
			"bend_l": [0.0, 0.0, 0.15, 0.60, 0.26, 0.5, 0.5, 0.0],
		},
	},
	# Power: a committed overhead blow. Weight rocks back and the lead knee
	# lifts while both arms rise; the lead foot stamps, the hips drive
	# through and the whole body drops into the strike, then rises slowly.
	"power": {
		"hand": {
			"foot_l": [0.0, 0.0, 0.28, -0.04, 0.36, 0.24, 0.90, 0.24, 1.25, 0.0],
			"lift_l": [0.0, 0.0, 0.28, 0.08, 0.35, 0.0, 0.92, 0.0, 1.05, 0.04, 1.2, 0.0],
			"shift_z": [0.0, 0.0, 0.30, -0.08, 0.40, 0.21, 0.48, 0.21, 0.75, 0.17, 1.25, 0.0],
			"sink": [0.0, 0.0, 0.30, 0.04, 0.40, 0.11, 0.48, 0.11, 0.75, 0.08, 1.25, 0.0],
			"crouch": [0.0, 0.0, 0.30, 0.04, 0.40, 0.15, 0.75, 0.10, 1.25, 0.0],
			"hip_yaw": [0.0, 0.0, 0.30, -0.15, 0.39, 0.30, 0.75, 0.25, 1.25, 0.0],
			"twist": [0.0, 0.0, 0.30, -0.30, 0.40, 0.22, 0.48, 0.26, 0.75, 0.18, 1.25, 0.0],
			"lean": [0.0, 0.0, 0.30, -0.16, 0.40, 0.50, 0.48, 0.50, 0.75, 0.36, 1.25, 0.0],
			"right": [0.0, 0.0, 0.30, -2.10, 0.40, -0.25, 0.48, -0.05, 0.75, 0.05, 1.25, 0.0],
			"bend_r": [0.0, 0.0, 0.30, 0.80, 0.40, 1.40, 0.48, 0.75, 0.75, 0.85, 1.25, 0.0],
			"left": [0.0, 0.0, 0.30, -1.70, 0.40, 0.0, 0.48, 0.15, 0.75, 0.10, 1.25, 0.0],
			"bend_l": [0.0, 0.0, 0.30, 0.65, 0.40, 1.15, 0.48, 0.78, 0.75, 0.70, 1.25, 0.0],
			"roll_r": [0.0, 0.0, 0.30, -0.12, 0.40, 0.22, 0.75, 0.18, 1.25, 0.0],
			"roll_l": [0.0, 0.0, 0.30, 0.12, 0.40, -0.22, 0.75, -0.18, 1.25, 0.0],
			"wrist": [0.0, 0.0, 0.30, -0.40, 0.40, 0.30, 1.25, 0.0],
			"wrist_l": [0.0, 0.0, 0.30, -0.40, 0.40, 0.30, 1.25, 0.0],
			"nod": [0.0, 0.0, 0.30, -0.06, 0.40, 0.12, 1.25, 0.0],
		},
		# The blade cocks back over the head, then cleaves down and forward.
		"blade": {
			"wrist": [0.0, 0.0, 0.30, -1.20, 0.40, 0.60, 0.48, 0.30, 0.75, 0.25, 1.25, 0.0],
			"bend_r": [0.0, 0.0, 0.30, 0.80, 0.40, 0.95, 0.48, 0.30, 0.75, 0.30, 1.25, 0.0],
		},
		# The staff head swings from behind the shoulders over and down.
		"staff": {
			"aim": [0.0, 0.0, 0.30, -1.45, 0.40, 1.30, 0.48, 1.35, 0.75, 1.10, 1.25, 0.0],
			"left": [0.0, 0.0, 0.30, -1.55, 0.40, -0.15, 0.75, -0.1, 1.25, 0.0],
			"roll_l": [0.0, 0.0, 0.30, 0.10, 0.40, -0.15, 1.25, 0.0],
		},
	},
	# Spark: gather, release, recover. Both hands draw in to the breastbone
	# as the body sinks and the eyes drop; a step and both palms thrust the
	# charge out at the foe; the arms float down as the weight comes back.
	"spark": {
		"hand": {
			"right": [0.0, 0.0, 0.26, 0.13, 0.34, -0.87, 0.44, -0.78, 0.75, 0.0],
			"bend_r": [0.0, 0.0, 0.26, -0.50, 0.34, 1.47, 0.44, 1.32, 0.75, 0.0],
			"roll_r": [0.0, 0.0, 0.26, 0.36, 0.34, -0.08, 0.75, 0.0],
			"left": [0.0, 0.0, 0.26, 0.37, 0.34, -0.53, 0.44, -0.47, 0.75, 0.0],
			"bend_l": [0.0, 0.0, 0.26, -0.70, 0.34, 1.27, 0.44, 1.14, 0.75, 0.0],
			"roll_l": [0.0, 0.0, 0.26, -0.38, 0.34, 0.06, 0.75, 0.0],
			"wrist": [0.0, 0.0, 0.26, 0.40, 0.34, -0.65, 0.44, -0.55, 0.75, 0.0],
			"wrist_l": [0.0, 0.0, 0.26, 0.40, 0.34, -0.65, 0.44, -0.55, 0.75, 0.0],
			"reach": [0.0, 0.0, 0.26, 0.24, 0.34, -0.10, 0.75, 0.0],
			"foot_l": [0.0, 0.0, 0.26, 0.0, 0.34, 0.12, 0.55, 0.12, 0.75, 0.0],
			"lift_l": [0.0, 0.0, 0.28, 0.0, 0.31, 0.04, 0.34, 0.0, 0.75, 0.0],
			"shift_z": [0.0, 0.0, 0.26, -0.05, 0.34, 0.12, 0.44, 0.10, 0.75, 0.0],
			"sink": [0.0, 0.0, 0.26, 0.035, 0.34, 0.02, 0.75, 0.0],
			"lean": [0.0, 0.0, 0.26, -0.08, 0.34, 0.18, 0.44, 0.15, 0.75, 0.0],
			"twist": [0.0, 0.0, 0.26, -0.06, 0.34, 0.06, 0.75, 0.0],
			"hip_yaw": [0.0, 0.0, 0.26, 0.05, 0.34, 0.20, 0.44, 0.18, 0.75, 0.0],
			"nod": [0.0, 0.0, 0.26, 0.14, 0.34, -0.10, 0.75, 0.0],
		},
		# With a staff the shaft is drawn upright to the chest, both hands on
		# it, then the head is thrown forward at the foe as the left hand opens.
		"staff": {
			"right": [0.0, 0.0, 0.26, 0.15, 0.34, -0.80, 0.44, -0.72, 0.75, 0.0],
			"bend_r": [0.0, 0.0, 0.26, -0.50, 0.34, 0.90, 0.44, 0.80, 0.75, 0.0],
			"aim": [0.0, 0.0, 0.26, -0.42, 0.34, 0.95, 0.44, 0.85, 0.75, 0.0],
			"left": [0.0, 0.0, 0.26, 0.20, 0.34, -0.60, 0.44, -0.52, 0.75, 0.0],
			"bend_l": [0.0, 0.0, 0.26, -0.50, 0.34, 1.15, 0.44, 1.0, 0.75, 0.0],
			"roll_l": [0.0, 0.0, 0.26, -0.15, 0.34, 0.40, 0.75, 0.0],
			"wrist_l": [0.0, 0.0, 0.26, 0.20, 0.34, -0.85, 0.75, 0.0],
		},
	},
}


## MOTION-03: reactions to confirmed server contacts (DEV-039 impacts).
## Offsets over whatever the body is doing, scaled by the contact's weight.
## hurt: a pulse lands; the head and chest are knocked back, the hips pushed
## off the feet, the arms thrown open, then the body gathers itself.
## down: the final pulse; a stagger, then a slump onto bent knees, held.
## block: a Ward takes the pulse; the guard is driven in and the weight back.
const REACTIONS := {
	"hurt": {
		"lean": [0.0, 0.0, 0.06, -0.22, 0.20, -0.06, 0.48, 0.0],
		"nod": [0.0, 0.0, 0.05, -0.28, 0.18, 0.06, 0.48, 0.0],
		"twist": [0.0, 0.0, 0.06, 0.14, 0.48, 0.0],
		"shift_z": [0.0, 0.0, 0.07, -0.07, 0.25, -0.03, 0.5, 0.0],
		"sink": [0.0, 0.0, 0.08, 0.04, 0.30, 0.02, 0.5, 0.0],
		"right": [0.0, 0.0, 0.06, 0.28, 0.42, 0.0],
		"left": [0.0, 0.0, 0.06, 0.34, 0.42, 0.0],
		"bend_r": [0.0, 0.0, 0.06, 0.30, 0.42, 0.0],
		"bend_l": [0.0, 0.0, 0.06, 0.30, 0.42, 0.0],
		"roll_r": [0.0, 0.0, 0.06, -0.15, 0.42, 0.0],
		"roll_l": [0.0, 0.0, 0.06, 0.15, 0.42, 0.0],
	},
	"down": {
		"lean": [0.0, 0.0, 0.08, -0.30, 0.40, 0.55, 1.30, 0.50, 1.9, 0.0],
		"nod": [0.0, 0.0, 0.07, -0.30, 0.40, 0.30, 1.30, 0.25, 1.9, 0.0],
		"shift_z": [0.0, 0.0, 0.08, -0.10, 0.40, -0.04, 1.9, 0.0],
		"sink": [0.0, 0.0, 0.10, 0.06, 0.40, 0.22, 1.30, 0.20, 1.9, 0.0],
		"right": [0.0, 0.0, 0.08, 0.30, 0.40, 0.45, 1.30, 0.40, 1.9, 0.0],
		"left": [0.0, 0.0, 0.08, 0.36, 0.40, 0.45, 1.30, 0.40, 1.9, 0.0],
		"bend_r": [0.0, 0.0, 0.08, 0.30, 0.40, 0.60, 1.30, 0.55, 1.9, 0.0],
		"bend_l": [0.0, 0.0, 0.08, 0.30, 0.40, 0.60, 1.30, 0.55, 1.9, 0.0],
	},
	"block": {
		"shift_z": [0.0, 0.0, 0.05, -0.07, 0.36, 0.0],
		"sink": [0.0, 0.0, 0.06, 0.03, 0.36, 0.0],
		"lean": [0.0, 0.0, 0.05, -0.07, 0.36, 0.0],
		"nod": [0.0, 0.0, 0.05, 0.09, 0.36, 0.0],
		"bend_r": [0.0, 0.0, 0.05, -0.14, 0.36, 0.0],
		"bend_l": [0.0, 0.0, 0.05, -0.14, 0.36, 0.0],
	},
	# A Ward that mends: after the block the chest lifts on a breath in.
	"mend": {
		"lean": [0.0, 0.0, 0.30, 0.0, 0.55, -0.06, 0.95, 0.0],
		"sink": [0.0, 0.0, 0.30, 0.0, 0.55, -0.012, 0.95, 0.0],
		"nod": [0.0, 0.0, 0.30, 0.0, 0.55, -0.06, 0.95, 0.0],
	},
}
const REACTION_LENGTH := {"hurt": 0.5, "down": 1.9, "block": 0.36, "mend": 0.95}
## A finishing strike holds its follow-through: time runs this slowly for
## FINAL_HOLD seconds after contact before the recovery.
const FINAL_RATE := 0.35
const FINAL_HOLD := 0.3


## Reaction offsets at t seconds; power 0..1 scales the whole reaction.
static func reaction(kind: String, t: float, power: float) -> Dictionary:
	var out := {}
	if not REACTIONS.has(kind) or t >= REACTION_LENGTH[kind]:
		return out
	for ch: String in REACTIONS[kind]:
		out[ch] = sample(REACTIONS[kind][ch], t) * power
	return out


## MOTION-07: the creature's pulse warning is up. The villager reads it:
## chin up and eyes on the foe, weight forward onto the balls of the feet
## with both heels lifting, hands drawn up a little, a held breath. It is
## an offset over the stance and stays well short of the Ward brace, so it
## never reads as a block.
const ALERT := {
	"nod": -0.07, "sink": 0.012, "shift_z": 0.015, "toe_l": 0.16, "toe_r": 0.16, "lift_l": 0.022, "lift_r": 0.022,
	"right": -0.2, "left": -0.2, "bend_r": -0.18, "bend_l": -0.18, "lean": 0.04,
}
const ALERT_IN := 0.12   # seconds to rise onto the toes once the warning shows


## The stance with the alert laid over it at weight w (0..1).
static func alert(pose: Dictionary, w: float, clock: float) -> Dictionary:
	var out := pose.duplicate()
	for ch: String in ALERT:
		out[ch] = out.get(ch, 0.0) + ALERT[ch] * w
	out.wrist = out.get("wrist", 0.0) + 0.01 * sin(clock * 19.0) * w   # held breath, small tremor
	return out


## MOTION-08: the fight is won. From the end of the finishing strike the
## villager lets the breath go, drops the guard and looks down at the fallen
## foe, then straightens, rolls the shoulders back once and ends exactly on
## the idle carry for their gear, so idle takes over without a jump.
const VICTORY := 1.8
const LOWER := {
	"hand": {
		"right": -0.18, "bend_r": -0.6, "roll_r": 0.04, "wrist": 0.1,
		"left": -0.12, "bend_l": -0.55, "roll_l": -0.03, "wrist_l": 0.08,
		"aim": -1.3, "twist": 0.04, "lean": 0.15, "nod": 0.24, "reach": 0.06,
		"crouch": 0.14, "sink": 0.02, "shift_z": 0.0, "shift_x": -0.01, "hip_yaw": -0.1,
		"foot_r": -0.08, "foot_l": 0.11, "lift_r": 0.0, "lift_l": 0.0, "toe_l": 0.0,
	},
	# The blade comes down, its point dipping toward the ground ahead.
	"blade": {"right": -0.3, "bend_r": -0.4, "wrist": 0.5},
	# The staff is grounded upright by the right foot, the left hand on it too.
	"staff": {"aim": -1.5, "right": -0.22, "bend_r": -0.95, "left": -0.4, "bend_l": -1.1, "roll_l": -0.25, "wrist_l": 0.2},
}
## Where each carry ends: CharacterView's resting values for that gear, with
## the idle weight on the right leg. A staff's wrist follows its aim.
const REST := {
	"": {
		"right": 0.06, "bend_r": -0.18, "roll_r": 0.0, "wrist": 0.07,
		"left": 0.06, "bend_l": -0.18, "roll_l": 0.0, "wrist_l": 0.06,
		"aim": -PI * 0.5, "twist": 0.0, "lean": 0.018, "nod": 0.0, "reach": 0.0,
		"crouch": 0.0, "sink": 0.0, "shift_z": 0.0, "shift_x": -0.03, "hip_yaw": 0.0,
		"foot_r": 0.0, "foot_l": 0.07, "lift_r": 0.0, "lift_l": 0.04, "toe_l": 0.2,
	},
	"tidebrand": {"right": -0.08, "bend_r": -0.42, "wrist": -0.04},
	"reed_staff": {"right": -0.24, "bend_r": -1.16},
	"rain_staff": {"right": -0.2, "bend_r": -1.7, "aim": -2.482},   # shouldered: wrist -0.6
}
const SHIELD_REST := {"left": -0.2, "bend_l": -1.02}   # the buckler arm's carry


## The won-fight settle, t seconds after the finishing strike played out.
static func settle(carry: String, shield: bool, t: float) -> Dictionary:
	var low: Dictionary = (LOWER.hand as Dictionary).duplicate()
	low.merge(LOWER.get(variant(carry), {}), true)
	var rest: Dictionary = (REST[""] as Dictionary).duplicate()
	rest.merge(REST.get(carry, {}), true)
	if shield:
		low.merge(SHIELD_REST, true)
		rest.merge(SHIELD_REST, true)
	var out := mix(stance(carry, shield), low, smoothstep(0.0, 0.55, t))
	out = mix(out, rest, smoothstep(0.85, VICTORY, t))
	# The breath goes out as the guard drops; then the chest opens and the
	# shoulders roll back once before the body is still.
	var exhale := sin(clampf(t / 0.9, 0.0, 1.0) * PI)
	out.sink += 0.012 * exhale
	out.nod += 0.04 * exhale
	var u := clampf((t - 0.8) / 0.7, 0.0, 1.0)
	var roll := sin(u * PI)
	out.lean -= 0.07 * roll
	out.reach -= 0.08 * roll
	out.twist += 0.05 * roll * sin(u * TAU)
	out.gaze = -0.9 * out.hip_yaw - 0.3 * out.twist
	return out


## MOTION-09: squaring up as a fight begins. From the idle carry the lead
## foot steps out and lands, the weight drops a touch, and the hands (or
## the gear) come up into guard just behind the feet.
const ENGAGE := 0.4
const LEG_CHANNELS := ["foot_r", "foot_l", "lift_r", "lift_l", "toe_l", "toe_r", "shift_x", "shift_z", "sink", "crouch", "hip_yaw"]


## The fight pose eased in from the idle carry, t seconds into the fight.
static func engage(fight: Dictionary, carry: String, shield: bool, t: float) -> Dictionary:
	var from: Dictionary = (REST[""] as Dictionary).duplicate()
	from.merge(REST.get(carry, {}), true)
	if shield:
		from.merge(SHIELD_REST, true)
	var legs := smoothstep(0.0, 0.26, t)
	var arms := smoothstep(0.05, ENGAGE, t)
	var out := fight.duplicate()
	for ch: String in from:
		out[ch] = lerpf(from[ch], fight.get(ch, 0.0), legs if LEG_CHANNELS.has(ch) else arms)
	out.lift_l += 0.085 * sin(clampf(t / 0.24, 0.0, 1.0) * PI)   # the lead foot's step
	out.sink += 0.015 * sin(clampf(t / 0.32, 0.0, 1.0) * PI)
	out.gaze = -0.9 * out.hip_yaw - 0.3 * out.twist
	return out


## How strongly a confirmed contact moves the body, 0..1.
static func reaction_power(info: Dictionary) -> float:
	var amount := float(info.get("amount", 0))
	var absorbed := float(info.get("absorbed", 0))
	if str(info.get("kind", "")) == "ward":
		return clampf(0.4 + absorbed / 10.0, 0.4, 1.0)
	var power := clampf(0.35 + amount / 8.0, 0.35, 1.0)
	return power * (0.8 if absorbed > 0.0 else 1.0)   # protection takes some of it


## The gear family that shapes a pose.
static func variant(carry: String) -> String:
	match carry:
		"tidebrand":
			return "blade"
		"reed_staff", "rain_staff":
			return "staff"
	return "hand"


## The fighting stance for this gear, before any move or breathing.
static func stance(carry: String, shield := false) -> Dictionary:
	var out: Dictionary = (READY.hand as Dictionary).duplicate()
	out.merge(READY.get(variant(carry), {}), true)
	if shield:
		out.merge(SHIELD_READY, true)
	return out


## One frame of combat motion.
## technique and since: the latest confirmed move and seconds since it came.
## guard_since: seconds the Ward has been up, or a negative number when down.
## released: seconds since the Ward came down (large when long ago).
static func pose(technique: String, since: float, guard_since: float, released: float, carry: String, shield: bool, clock: float) -> Dictionary:
	var kind := variant(carry)
	var out := stance(carry, shield)
	# A live stance: breathe, and shift the weight between the feet.
	out.sink += 0.006 * sin(clock * 2.6)
	out.shift_x += 0.018 * sin(clock * 1.3)
	out.twist += 0.03 * sin(clock * 1.3 + 0.6)
	if MOVES.has(technique) and since < LENGTH[technique]:
		var tracks: Dictionary = (MOVES[technique].hand as Dictionary).duplicate()
		tracks.merge(MOVES[technique].get(kind, {}), true)
		for ch: String in tracks:
			out[ch] += sample(tracks[ch], since)
		if technique == "spark" and since < CONTACT.spark:
			# Gathering: the held charge makes the hands shiver.
			var shiver := 0.05 * smoothstep(0.08, 0.26, since) * sin(clock * 47.0)
			out.wrist += shiver
			out.wrist_l -= shiver
			out.bend_r += 0.5 * shiver
	var guard := ward_weight(guard_since, released)
	if guard > 0.0:
		var brace: Dictionary = (WARD.hand as Dictionary).duplicate()
		if shield:
			brace.merge(WARD.shield, true)
		elif kind != "hand":
			brace.merge(WARD[kind], true)
		var tension := 0.012 * sin(clock * 21.0) * guard
		for ch: String in brace:
			out[ch] = lerpf(out[ch], brace[ch], guard)
		out.bend_r += tension
		out.bend_l -= tension
	if released < WARD_OUT:
		for ch: String in ABSORB:
			out[ch] += sample(ABSORB[ch], released)
	# Elbows never bend backwards: move offsets are authored on the open-hand
	# stance, and a straighter gear grip would otherwise carry them past
	# straight at contact.
	out.bend_r = elbow_limit(out.bend_r)
	out.bend_l = elbow_limit(out.bend_l)
	# Eyes stay on the foe whatever the hips and chest are doing.
	out.gaze = -0.9 * out.hip_yaw - 0.3 * out.twist
	return out


## Soft joint limit: unchanged up to ELBOW_SOFT before straight, then eases
## to ELBOW_STRAIGHT with no kink, however far a sum overshoots.
const ELBOW_STRAIGHT := -0.05
const ELBOW_SOFT := 0.2
static func elbow_limit(bend: float) -> float:
	var knee := ELBOW_STRAIGHT - ELBOW_SOFT
	if bend <= knee:
		return bend
	return ELBOW_STRAIGHT - ELBOW_SOFT * exp((knee - bend) / ELBOW_SOFT)


## Crossfade two poses channel by channel (k = 0 is a, 1 is b).
static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := b.duplicate()
	for ch: String in b:
		out[ch] = lerpf(a.get(ch, b[ch]), b[ch], k)
	return out


## 0..1: how far the Ward brace is in. Fast up, slower down.
static func ward_weight(guard_since: float, released: float) -> float:
	if guard_since >= 0.0:
		return smoothstep(0.0, WARD_IN, guard_since)
	return 1.0 - smoothstep(0.05, WARD_OUT, released)


## Evaluate a [t, v, t, v, ...] track with eased segments.
static func sample(keys: Array, t: float) -> float:
	if t <= keys[0]:
		return keys[1]
	for i in range(2, keys.size(), 2):
		if t <= keys[i]:
			var a: float = keys[i - 2]
			var k := (t - a) / maxf(keys[i] - a, 0.0001)
			return lerpf(keys[i - 1], keys[i + 1], k * k * (3.0 - 2.0 * k))
	return keys[keys.size() - 1]
