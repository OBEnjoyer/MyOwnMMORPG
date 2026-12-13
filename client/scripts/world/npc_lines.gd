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


## DEV-040: what Iven says at her window at each stage of A Knock in the
## Millrace (Story's text), from the local character's journal entry. Long
## lines are said in bubble-sized parts, one after another (see parts()).
const MILLRACE := {
	"available": [
		"Third length this week gone off the arm. Not cut. Unpicked, from one corner.",
		"I tie a thread on my finger while the blue dries. So I know where it is. Not that it helps.",
	],
	"thread": [
		"Upriver? There's nothing up there but the mill and the wheel. And the wheel's never wanted for clothes.",
		"Follow it, then. If it's one of Linn's apprentices I want to hear the excuse.",
	],
	"den": [
		"Under the wheel. Of course it is. Mills eat everything.",
		"It knocks, you say? Well, knock back harder.",
	],
	"racehob": [
		"You saw it? A beast with my blue down its back like a lord's sash. I don't know whether to be cross or flattered.",
		"Write it down in your book before you forget it. I want it on record that my blue was worth stealing.",
	],
	"complete": [
		"I put the offcuts out by the race. It takes those now. Leaves my Kingfisher be.",
		"No thread on my finger these days. Feels bare. I'm getting used to it.",
		"Left a length out all night and it was still there at dawn. First time since spring.",
	],
	"complete_night": [
		"Hear it? Knocking for its supper. The basket's full, the greedy thing.",
	],
}


## The millrace stage Iven speaks to, or "" for her everyday greetings: no
## story on this server, or not yet offered. Active stages follow the ordered
## objectives (thread, den, racehob); after the claim she has a night line.
static func millrace_key(q: Dictionary, night: bool) -> String:
	match str(q.get("status", "")):
		"available":
			return "available"
		"complete":
			return "complete_night" if night else "complete"
		"active":
			var done := 0
			for o: Dictionary in q.get("objectives", []):
				if int(o.get("required", 0)) <= 0 or int(o.get("current", 0)) < int(o.required):
					break
				done += 1
			return ["available", "thread", "den", "racehob"][mini(done, 3)]
	return ""


## The nth of Iven's lines for a millrace stage, or "" when there is none.
static func millrace_line(key: String, n: int) -> String:
	var lines: Array = MILLRACE.get(key, [])
	return "" if lines.is_empty() else str(lines[posmod(n, lines.size())])


## Splits a line at sentence ends into parts that each fit one bubble, so a
## long line is said in turn and never cut off.
static func parts(text: String) -> Array[String]:
	var sentences: Array[String] = []
	var start := 0
	for i in text.length():
		if text[i] in [".", "?", "!"] and (i + 1 == text.length() or text[i + 1] == " "):
			sentences.append(text.substr(start, i + 1 - start).strip_edges())
			start = i + 1
	if start < text.length() and text.substr(start).strip_edges() != "":
		sentences.append(text.substr(start).strip_edges())
	var out: Array[String] = []
	for s in sentences:
		if not out.is_empty() and out[-1].length() + 1 + s.length() <= SpeechBubble.MAX_SHOWN:
			out[-1] += " " + s
		else:
			out.append(s)
	return out
