class_name GatherMotion
extends RefCounted
## Original full-body motion for chopping, mining and fishing (MOTION-02).
##
## Like CombatMotion, a pose is a set of named channels in CharacterView's
## units, including the planted feet, pelvis drive and hip turn. Nothing
## here changes the server's timing: a stroke cycle is whatever length
## CharacterView derives from the server's work window, and fishing reads the
## server's progress. Contact stays at CONTACT of each cycle because
## CharacterView reports that moment for chips and sound.

const CONTACT := 0.64     # fraction of a stroke cycle where the tool meets the work
const CAST_SPAN := 1.6    # seconds a full cast takes; a short window compresses it
const FINISH := 0.8       # seconds a successful harvest takes to settle

## Strokes, as [phase, value, ...] over one swing; the last key repeats the
## first so cycles join. Phases: rest 0, anticipation dip 0.10, top of the
## lift 0.46, hips lead 0.54, contact 0.64, recoil 0.70, pull free 0.80.
const STROKES := {
	# An axe cut: the hips open first and the shoulders follow, the weight
	# moves from the rear foot into the front and the blade jars in the wood.
	"tree": {
		"right": [0.0, -0.80, 0.46, -1.36, 0.64, -1.02, 0.70, -1.10, 0.80, -0.92, 1.0, -0.80],
		"bend_r": [0.0, -0.62, 0.46, -0.98, 0.64, -0.14, 0.70, -0.24, 0.80, -0.45, 1.0, -0.62],
		"left": [0.0, -0.48, 0.46, -0.86, 0.64, -0.78, 0.80, -0.62, 1.0, -0.48],
		"bend_l": [0.0, -0.70, 0.46, -0.98, 0.64, -0.52, 0.80, -0.60, 1.0, -0.70],
		"wrist": [0.0, 0.84, 0.46, 0.90, 0.64, 1.06, 0.70, 0.98, 1.0, 0.84],
		"twist": [0.0, 0.05, 0.46, 0.42, 0.54, 0.36, 0.64, -0.30, 0.80, -0.12, 1.0, 0.05],
		"hip_yaw": [0.0, -0.28, 0.46, -0.12, 0.54, -0.30, 0.64, -0.40, 0.80, -0.32, 1.0, -0.28],
		"lean": [0.0, 0.14, 0.46, -0.02, 0.64, 0.42, 0.70, 0.37, 0.80, 0.24, 1.0, 0.14],
		"reach": [0.0, 0.22, 0.46, 0.20, 0.64, 0.33, 1.0, 0.22],
		"crouch": [0.0, 0.20, 0.10, 0.24, 0.46, 0.16, 0.64, 0.36, 0.80, 0.26, 1.0, 0.20],
		"sink": [0.0, 0.02, 0.10, 0.035, 0.46, 0.01, 0.64, 0.05, 0.70, 0.045, 1.0, 0.02],
		"shift_z": [0.0, 0.0, 0.10, 0.01, 0.46, -0.06, 0.54, -0.02, 0.64, 0.07, 0.80, 0.02, 1.0, 0.0],
		"nod": [0.0, 0.12, 0.46, 0.06, 0.64, 0.16, 1.0, 0.12],
	},
	# A pick blow: both hands rise overhead, the knees fold into the stroke,
	# the handle jolts back up off the stone, then the point is levered out.
	"rock": {
		"right": [0.0, -0.80, 0.46, -2.35, 0.64, -1.00, 0.70, -1.20, 0.82, -0.85, 1.0, -0.80],
		"bend_r": [0.0, -0.62, 0.46, -1.00, 0.64, -0.18, 0.70, -0.26, 0.82, -0.40, 1.0, -0.62],
		"left": [0.0, -0.55, 0.46, -2.05, 0.64, -0.85, 0.82, -0.70, 1.0, -0.55],
		"bend_l": [0.0, -0.70, 0.46, -1.00, 0.64, -0.35, 0.82, -0.55, 1.0, -0.70],
		"wrist": [0.0, 0.84, 0.46, 0.50, 0.64, 1.25, 0.70, 1.08, 0.82, 1.00, 1.0, 0.84],
		"twist": [0.0, -0.02, 0.46, 0.08, 0.64, -0.14, 0.82, 0.06, 1.0, -0.02],
		"hip_yaw": [0.0, -0.12, 0.46, -0.08, 0.64, -0.18, 1.0, -0.12],
		"lean": [0.0, 0.20, 0.10, 0.24, 0.46, -0.12, 0.64, 0.70, 0.70, 0.60, 0.82, 0.48, 1.0, 0.20],
		"reach": [0.0, 0.22, 0.46, 0.25, 0.64, 0.33, 1.0, 0.22],
		"crouch": [0.0, 0.24, 0.10, 0.30, 0.46, 0.18, 0.64, 0.62, 0.82, 0.40, 1.0, 0.24],
		"sink": [0.0, 0.03, 0.10, 0.05, 0.46, 0.0, 0.64, 0.12, 0.70, 0.10, 0.82, 0.07, 1.0, 0.03],
		"shift_z": [0.0, 0.0, 0.46, -0.05, 0.64, 0.06, 0.82, 0.0, 1.0, 0.0],
		"nod": [0.0, 0.30, 0.46, 0.18, 0.64, 0.36, 1.0, 0.30],
	},
}
## Where the feet stand for each kind of work (ahead of the hips, metres).
const FEET := {
	"tree": {"foot_l": 0.17, "foot_r": -0.15},
	"rock": {"foot_l": 0.13, "foot_r": -0.13},
	"fish": {"foot_l": 0.16, "foot_r": -0.12},
}
## Fishing between the cast and the bite: rod held out, weight on the back foot.
const WAIT := {
	"right": -0.50, "bend_r": -0.60, "wrist": 0.80, "left": -0.40, "bend_l": -0.95,
	"reach": 0.38, "lean": 0.08, "nod": 0.30, "twist": -0.13, "hip_yaw": -0.18,
	"crouch": 0.10, "sink": 0.02, "shift_z": -0.02,
}
## Cast keys in seconds of a full-length cast: draw the rod back over the
## shoulder, whip it forward with a step of weight, then settle to wait.
const CAST := {
	"right": [0.0, -0.50, 0.25, -1.15, 0.38, -0.35, 0.70, -0.50],
	"bend_r": [0.0, -0.60, 0.25, -0.95, 0.38, -0.45, 0.70, -0.60],
	"wrist": [0.0, 0.80, 0.25, 0.60, 0.38, 0.95, 0.70, 0.80],
	"lean": [0.0, 0.08, 0.25, -0.08, 0.38, 0.18, 0.70, 0.08],
	"twist": [0.0, -0.13, 0.25, -0.25, 0.38, -0.05, 0.70, -0.13],
	"hip_yaw": [0.0, -0.18, 0.25, -0.05, 0.36, -0.28, 0.70, -0.18],
	"shift_z": [0.0, -0.02, 0.25, -0.05, 0.38, 0.07, 0.70, -0.02],
	"nod": [0.0, 0.30, 0.25, 0.10, 0.45, 0.30],
}
## Fishing by server progress: the line takes tension at BITE (the body
## stills and leans in, the rod not yet moving), the rod is set at SET,
## reeled in to LAND and lifted clear.
const BITE := 0.66
const SET := 0.72
const REEL := 0.78
const LAND := 0.96

## After a successful harvest, the tool rests and the body straightens.
const FINISHES := {
	"tree": {"right": -0.55, "bend_r": -1.15, "wrist": 0.35, "left": -0.30, "bend_l": -0.50, "lean": 0.02, "nod": 0.05, "twist": 0.08, "hip_yaw": -0.15, "shift_z": -0.04, "sink": 0.0, "crouch": 0.0, "reach": 0.1},
	"rock": {"right": -0.45, "bend_r": -0.95, "wrist": 0.55, "left": -0.25, "bend_l": -0.45, "lean": 0.06, "nod": 0.08, "twist": 0.0, "hip_yaw": -0.08, "shift_z": -0.03, "sink": 0.0, "crouch": 0.0, "reach": 0.1},
	"fish": {"right": -1.25, "bend_r": -0.90, "wrist": 0.55, "left": -0.70, "bend_l": -1.40, "lean": -0.04, "nod": 0.05, "twist": -0.05, "hip_yaw": -0.10, "shift_z": -0.04, "sink": 0.0, "crouch": 0.0, "reach": 0.30},
}


## MOTION-05: foraging on one knee. The lead foot is planted with its knee
## up, the rear knee nearly touches the ground and the free hand rests on the
## lead knee. One pluck: reach down, grasp, pull up with a twist, stow at
## the hip. FORAGE_CYCLE matches the earlier pluck rhythm.
const FORAGE_CYCLE := TAU / 4.4
const KNEEL := {"foot_l": 0.22, "foot_r": -0.24, "sink": 0.36, "shift_z": 0.04, "hip_yaw": -0.15, "crouch": 0.0}
const PLUCK := {
	"right": [0.0, -1.30, 0.35, -0.98, 0.45, -0.96, 0.65, -1.45, 0.85, -0.60, 1.0, -1.30],
	"bend_r": [0.0, -0.50, 0.35, -0.20, 0.45, -0.22, 0.65, -1.10, 0.85, -1.30, 1.0, -0.50],
	"roll_r": [0.0, 0.0, 0.65, 0.05, 0.85, 0.35, 1.0, 0.0],
	"wrist": [0.0, 0.20, 0.35, 0.40, 0.45, 0.72, 0.65, 0.70, 0.85, 0.30, 1.0, 0.20],
	"left": [0.0, -0.60, 0.75, -0.60, 0.85, -0.40, 1.0, -0.60],
	"bend_l": [0.0, -0.90, 0.75, -0.90, 0.85, -0.80, 1.0, -0.90],
	"lean": [0.0, 0.70, 0.35, 0.92, 0.45, 0.92, 0.65, 0.62, 0.85, 0.55, 1.0, 0.70],
	"twist": [0.0, -0.10, 0.35, -0.15, 0.65, -0.30, 0.85, 0.15, 1.0, -0.10],
	"nod": [0.0, 0.35, 0.40, 0.42, 0.65, 0.25, 0.85, 0.20, 1.0, 0.35],
	"reach": [0.0, 0.10, 0.85, 0.25, 1.0, 0.10],
	"sink": [0.0, 0.36, 0.40, 0.37, 0.65, 0.34, 1.0, 0.36],
}

## Crafting stays in its existing arm work; these place the feet and move
## the weight with each recipe's rhythm. beat and sweep are the recipe's
## own oscillators (sin and cos of the work clock).
const CRAFT_FEET := {
	"": {"foot_l": 0.12, "foot_r": -0.10, "sink": 0.015},
	"stew": {"foot_l": 0.08, "foot_r": -0.06, "sink": 0.02},
	"flax": KNEEL,
	"cloth": {"foot_l": 0.10, "foot_r": -0.08, "sink": 0.015},
	"board": {"foot_l": 0.22, "foot_r": -0.20, "sink": 0.04},
	"rivets": {"foot_l": 0.14, "foot_r": -0.12, "sink": 0.03},
	"plate": {"foot_l": 0.08, "foot_r": -0.06, "sink": 0.02},
	"inlay": {"foot_l": 0.08, "foot_r": -0.06, "sink": 0.02},
	"skiff": {"foot_l": 0.20, "foot_r": -0.18, "sink": 0.0},
	"chart": {"foot_l": 0.06, "foot_r": -0.05, "sink": 0.0},
	"bellwork": {"foot_l": 0.16, "foot_r": -0.10, "sink": 0.0, "shift_z": 0.03},
	"contribute": {"foot_l": 0.16, "foot_r": -0.10, "sink": 0.0, "shift_z": 0.03},
	"stitch": {"foot_l": 0.09, "foot_r": -0.07, "sink": 0.02},
}
## MOTION-12: a gear pattern arrives as its own id; it works like its
## skill's material (weaving at the loom, smithing at the anvil, engraving,
## carpentry, and crafting stitches leather and cloth). Unknown ids keep the
## general bench beat.
const CRAFT_FAMILY := {
	"reed_coat": "cloth", "wake_cape": "cloth", "chime_mantle": "cloth", "star_cape": "cloth",
	"tidebrand": "rivets",
	"toll_amulet": "plate", "dusk_circlet": "plate", "moon_pendant": "plate",
	"bracken_guard": "board", "briar_boots": "board",
	"fen_boots": "stitch", "kiln_gloves": "stitch", "pearl_gloves": "stitch",
}


## The motion family for a craft id.
static func craft_family(recipe: String) -> String:
	return CRAFT_FAMILY.get(recipe, recipe)


static func forage(t: float) -> Dictionary:
	var phase := fposmod(t, FORAGE_CYCLE) / FORAGE_CYCLE
	var out: Dictionary = KNEEL.duplicate()
	for ch: String in PLUCK:
		out[ch] = CombatMotion.sample(PLUCK[ch], phase)
	return out


## Feet and weight for a recipe. The weight follows the work: it swings
## with a stir or a shuttle, drives with a push and drops into a blow.
static func craft_stance(recipe: String, beat: float, sweep: float) -> Dictionary:
	var out: Dictionary = (CRAFT_FEET.get(recipe, CRAFT_FEET[""]) as Dictionary).duplicate()
	out.merge({"shift_x": 0.0, "shift_z": 0.0}, false)
	match recipe:
		"stew":
			out.shift_x += 0.025 * sweep
			out.shift_z += 0.015 * beat
		"cloth":
			out.shift_x += 0.02 * beat
		"board":
			out.shift_z += 0.03 + 0.05 * beat
		"rivets":
			out.sink += 0.035 * smoothstep(-0.32, 0.85, beat)
		"chart", "":
			out.shift_x += 0.01 * sweep
	return out


## A stroke pose at a fraction of its cycle, for "tree" or "rock".
static func stroke(kind: String, phase: float) -> Dictionary:
	var tracks: Dictionary = STROKES.get(kind, STROKES.tree)
	var out := {}
	for ch: String in tracks:
		out[ch] = CombatMotion.sample(tracks[ch], phase)
	out.merge(FEET.get(kind, FEET.tree))
	return out


## Fishing pose. t is seconds into the work, progress the server's 0..1 and
## span the whole window in seconds (a short window compresses the cast).
static func fish(t: float, progress: float, span: float, clock: float) -> Dictionary:
	var out: Dictionary = WAIT.duplicate()
	out.merge(FEET.fish)
	var squeeze := clampf(span / CAST_SPAN, 0.35, 1.0) if span > 0.0 else 1.0
	var ct := t / squeeze
	if ct < 0.70:
		for ch: String in CAST:
			out[ch] = CombatMotion.sample(CAST[ch], ct)
	else:
		# Waiting: tiny corrections at the wrist, a slow shift of weight.
		out.wrist += 0.03 * sin(clock * 2.1) + 0.015 * sin(clock * 5.3)
		out.shift_z += 0.012 * sin(clock * 0.9)
		out.shift_x = 0.015 * sin(clock * 0.9 + 1.2)
		out.nod += 0.03 * sin(clock * 0.7)
	var held := smoothstep(BITE, BITE + 0.03, progress) - smoothstep(SET, SET + 0.02, progress)
	if held > 0.0:
		# The line pulls first: eyes down to the float, a lean in, stillness.
		out.nod += 0.08 * held
		out.lean += 0.06 * held
		out.wrist -= 0.03 * held
	var hook := smoothstep(SET, SET + 0.03, progress)
	if hook > 0.0:
		var reel := smoothstep(REEL, REEL + 0.02, progress)
		var land := smoothstep(LAND, 1.0, progress)
		var crank := sin(clock * 17.0) * reel * (1.0 - land)
		var pump := 0.05 * sin(clock * 3.1) * reel * (1.0 - land)
		var lift := {
			"right": -1.05 + 0.20 * reel - 0.35 * land, "bend_r": -0.85 + 0.10 * reel,
			"wrist": 0.65 + pump, "left": -0.45 + 0.12 * crank, "bend_l": -0.95 + 0.23 * crank,
			"lean": -0.12 + 0.06 * reel, "shift_z": -0.06 + 0.03 * reel, "sink": 0.04 - 0.02 * land,
			"nod": 0.22, "twist": -0.10, "hip_yaw": -0.22,
		}
		for ch: String in lift:
			out[ch] = lerpf(out[ch], lift[ch], hook)
	return out


## How taut the line is, 0 slack to 1 under load.
static func line_tension(t: float, progress: float, span: float) -> float:
	var squeeze := clampf(span / CAST_SPAN, 0.35, 1.0) if span > 0.0 else 1.0
	var flight := 1.0 - smoothstep(0.25 * squeeze, 0.5 * squeeze, t)   # snapped straight by the cast
	var bite := smoothstep(BITE, BITE + 0.03, progress)
	return maxf(flight * smoothstep(0.0, 0.2 * squeeze, t), bite)


## The settle after a successful harvest, blended from the work pose.
static func finish(kind: String, since: float, work: Dictionary) -> Dictionary:
	var rest: Dictionary = FINISHES.get(kind, FINISHES.tree).duplicate()
	rest.merge(FEET.get(kind, FEET.tree))
	var k := smoothstep(0.0, 0.35, since)
	var out := CombatMotion.mix(work, rest, k)
	# One settling breath out as it ends.
	out.sink = out.get("sink", 0.0) + 0.012 * sin(clamp(since / FINISH, 0.0, 1.0) * PI)
	return out


## MOTION-11: an exchange at a merchant's counter. The free hand reaches
## across palm up, holds while the goods change hands with a nod of thanks,
## then draws back to stow what came back at the hip, and the body settles.
## Tracks are written for the right arm; CharacterView mirrors them to the
## left when the right hand holds gear.
const EXCHANGE := 1.4
const EXCHANGE_KEYS := {
	"arm": [0.0, 0.06, 0.3, -0.95, 0.6, -0.9, 0.85, 0.12, 1.15, 0.06],
	"bend": [0.0, -0.18, 0.3, -0.45, 0.6, -0.5, 0.85, -1.0, 1.15, -0.18],
	"wrist": [0.0, 0.07, 0.3, -0.35, 0.6, -0.3, 0.85, 0.3, 1.15, 0.07],
	"roll": [0.0, 0.0, 0.3, 0.1, 0.6, 0.1, 0.85, -0.12, 1.15, 0.0],
	"lean": [0.0, 0.018, 0.3, 0.12, 0.6, 0.1, 0.85, 0.06, 1.15, 0.018],
	"nod": [0.0, 0.0, 0.25, 0.14, 0.45, 0.22, 0.58, 0.04, 0.85, 0.2, 1.15, 0.0],
	"twist": [0.0, 0.0, 0.3, 0.06, 0.6, 0.04, 0.85, -0.1, 1.15, 0.0],
	"shift_z": [0.0, 0.0, 0.3, 0.025, 0.6, 0.02, 0.9, 0.0],
}


static func exchange(t: float) -> Dictionary:
	var out := {}
	for ch: String in EXCHANGE_KEYS:
		out[ch] = CombatMotion.sample(EXCHANGE_KEYS[ch], t)
	return out


## 0..1: how much the exchange owns the arm and chest.
static func exchange_weight(t: float) -> float:
	return smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(1.15, EXCHANGE, t))
