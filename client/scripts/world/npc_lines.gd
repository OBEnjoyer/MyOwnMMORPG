class_name NpcLines
extends RefCounted
## What the village's traders say overhead (World speech): a greeting when
## you open their counter and thanks after a trade the server settled.
## Flavour only: nothing here changes stock, prices or progress. Lines turn
## over in order, so a regular customer hears each one before any repeats.

const GREET := {
	"nella": [
		"Fair winds. What have you brought me?",
		"Glimmer dust keeps well, if you have any.",
		"Mind the cart wheel. It bites.",
		"The marsh road was kind today. Was it kind to you?",
	],
	"tamsin": [
		"Straight boards and bright rivets: that is what Larkcross needs.",
		"The tower crew pay well for honest work.",
		"Let me see what came off your bench.",
		"Wipe your boots. The square was swept this morning.",
	],
	"iven": [
		"Every colour here was a story first.",
		"Hold still. The light is good for cloth today.",
		"Madder, woad, a little river green. What suits you?",
	],
}
const THANKS := {
	"nella": [
		"A fair trade. Spend those marks well.",
		"That will travel nicely.",
		"Pleasure, as always.",
	],
	"tamsin": [
		"Good work. I will put it to use.",
		"The belfry will be glad of this.",
		"Marks counted. Come again.",
	],
}
## A trader greets the same customer at most this often (seconds).
const GREET_EVERY := 25.0


## The nth line of a kind ("greet" or "thanks") for a trader id, or "" when
## that trader has none.
static func line(kind: String, id: String, n: int) -> String:
	var table: Dictionary = GREET if kind == "greet" else THANKS
	var lines: Array = table.get(id, [])
	return "" if lines.is_empty() else str(lines[posmod(n, lines.size())])
