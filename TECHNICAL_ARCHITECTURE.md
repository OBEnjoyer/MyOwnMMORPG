# Bellwater • local v1 design

A single Go process owns one village. Godot 4 renders low-poly scenery and
interpolates between positions. Clients submit intentions. A 250 ms server
step advances each player at most one cardinal tile. Uniform movement costs
make breadth-first search sufficient here. Characters can share tiles.
Gathering routes to a free neighboring tile, consumes time, and awards
one player per ready node. A new valid destination replaces the old plan.

## Coordinates

The grid has 21 columns and 17 rows, indexed from zero. Tile centers map to
Godot (x, 0, y). East increases x, south increases y. Spawn at (10,8) or a
nearby free tile. River column 15 has a single crossing at row 8. The two
houses occupy columns 3–5 and 9–11 on rows 3–5. Resource tiles remain solid
during regrowth. All remaining ground is traversable.

| Kind | IDs and tile centers | Reward |
| --- | --- | --- |
| tree | t1 (7,7), t2 (4,10), t3 (12,12) | wood + woodcutting XP |
| rock | r1 (12,6), r2 (17,7), r3 (18,10) | ore + mining XP |

## Transport

One JSON object per WebSocket text frame at `ws://127.0.0.1:8787/ws`.
Send hello first. Names start with an ASCII letter and contain up to 16
letters, digits or underscores. A name selects a local save slot.

```json
{"type":"hello","name":"Fern"}
{"type":"move","x":9,"y":8}
{"type":"gather","id":"t1"}
{"type":"stop"}
```

Each snapshot replaces previous state. A shortened example follows. Players
and resources are public to the village. Only the receiving character's
inventory and XP appear. Actions are `idle`, `walk` and `gather`.

```json
{"type":"state","v":1,"tick":1,"you":"Fern","players":[{"name":"Fern","x":10,"y":8,"action":"idle"}],"nodes":[{"id":"t1","kind":"tree","x":7,"y":7,"ready":true}],"inventory":{"wood":0,"ore":0},"xp":{"woodcutting":0,"mining":0}}
{"type":"error","code":"invalid","message":"Choose an open tile."}
```

## Storage boundary

The server uses a versioned JSON record in a local bbolt database.
A mutex serializes joins, commands, steps and disconnects. Each step with
movement or rewards commits once before sending snapshots. Resource timers
are absolute milliseconds on the server clock. Four gathering steps award
one material and ten skill XP. A node recovers after eight seconds, including
time spent offline. Disconnecting clears all pending actions. A failed save
cancels plans and keeps the prior in-memory positions, cooldowns and rewards.
Unsupported versions, empty files and invalid slot values fail startup.

The listener accepts up to 16 local sockets. Hello has a five-second deadline.
Each connection has a 512-byte input limit per message, a 20-command
one-second window and eight queued outgoing messages. A slow reader is
disconnected. A village holds 256 case-insensitive character slots.
Full snapshots and synchronous local saves bound this design to a small
village. Before multiple hosts or
market operations, move ownership transfers to transactions with constraints,
idempotency keys and tested restore procedures.
