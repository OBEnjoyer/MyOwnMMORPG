# Measuring a village frame

The first measurement uses the [Godot probe](../client/tests/perf_probe.gd)
at f66af93 on Windows, Godot 4.8 stable, Vulkan Forward+ and an NVIDIA
GeForce RTX 3080. The window was 1600×900 with vertical sync disabled.
The camera stayed above the village square at 10:30 in clear weather.

Each preset warmed up for 60 frames. The table covers the following 240
frames per preset. Frame time measures the interval between consecutive
process callbacks. GPU time is Godot's viewport measurement. The two
measurements overlap and should not be added.

| Preset | Median frame (ms) | 95th percentile frame (ms) | Median GPU (ms) | 95th percentile GPU (ms) |
| --- | ---: | ---: | ---: | ---: |
| Low | 0.87 | 1.56 | 0.81 | 1.32 |
| Medium | 2.26 | 3.20 | 2.15 | 3.12 |
| High | 2.84 | 3.72 | 2.65 | 3.65 |
| Ultra | 4.63 | 5.12 | 4.53 | 5.05 |

## With the distant landscape

The same camera at 67127c5 includes the new landscape, with one run
at 10:30 in clear weather and another at 21:00 in rain. Each cell
reports the median and 95th percentile in milliseconds across 240 frames.

| Preset | Clear frame | Clear GPU | Rain frame | Rain GPU |
| --- | ---: | ---: | ---: | ---: |
| Low | 1.05 / 1.80 | 0.80 / 1.28 | 0.95 / 1.51 | 0.82 / 1.32 |
| Medium | 2.28 / 3.16 | 2.17 / 3.09 | 2.48 / 3.18 | 2.22 / 3.11 |
| High | 2.93 / 3.72 | 2.68 / 3.67 | 3.02 / 3.86 | 2.95 / 3.77 |
| Ultra | 4.65 / 5.13 | 4.55 / 5.07 | 4.95 / 5.41 | 4.85 / 5.34 |

These short samples cover the environment without players or a HUD.
Time of day and weather both change between samples. They cannot
isolate the cost of rain or establish a minimum GPU for multiplayer.
A crowded street, shoreline, dungeon, startup and memory use need
separate measurements. Compare the same camera and weather on each device.

## Village square, Lowmere and Bellglass Hollow

The [connected probe](../tools/tests/crowd.gd) ran client 5080aa3 on
the same RTX 3080 at 1600 × 900 with vertical sync off. Each location
started in its own village on the same PC. Seven idle connections stayed
in the [square](screenshots/bellwater-square.png). The rendered client
kept the HUD open in three locations. The first view includes all eight
players. At the [riverbank](screenshots/bellwater-shore.png) at (14,26),
the camera faces south over moving water, reeds and marsh mist. In
[Bellglass Hollow](screenshots/bellwater-cave.png), Fern stands between
the stone pillars at (37,23) facing the Cairnweaver.

Each preset had two seconds to settle, followed by 600 frames with all
eight connections present. The sky preview stayed at 10:30 in clear
weather. The last column counts live server ticks during each sample.
Time cells give the median and 95th percentile in milliseconds. Memory
is Godot's reported video memory in use at the end of a sample.

| Location | Preset | Frame (ms) | GPU (ms) | MiB | Ticks |
| --- | --- | ---: | ---: | ---: | ---: |
| Square | Low | 5.55 / 6.87 | 1.11 / 1.75 | 206 | 14 |
| Square | Medium | 6.20 / 6.93 | 2.33 / 3.33 | 272 | 15 |
| Square | High | 6.68 / 9.85 | 2.82 / 3.79 | 301 | 17 |
| Square | Ultra | 6.63 / 7.48 | 4.29 / 4.95 | 453 | 16 |
| Lowmere | Low | 3.92 / 4.72 | 1.06 / 1.73 | 206 | 9 |
| Lowmere | Medium | 4.22 / 4.95 | 2.20 / 3.17 | 271 | 10 |
| Lowmere | High | 4.28 / 4.92 | 2.71 / 3.71 | 300 | 11 |
| Lowmere | Ultra | 4.74 / 5.60 | 4.39 / 5.04 | 453 | 11 |
| Hollow | Low | 3.01 / 3.84 | 0.77 / 1.24 | 206 | 7 |
| Hollow | Medium | 3.05 / 3.75 | 2.02 / 2.91 | 272 | 7 |
| Hollow | High | 3.26 / 3.95 | 2.42 / 3.31 | 301 | 8 |
| Hollow | Ultra | 4.04 / 5.14 | 3.73 / 4.47 | 453 | 10 |

These short samples cover one GPU. They exclude startup and peak memory.
The camera, visible players and scenery differ between locations. The
measurements cannot isolate the cost of any one effect. Earlier High
runs in the square measured 5.29 / 6.90 ms at e1b6e9d and 5.47 / 7.17
ms at d41e4a2. Neither run visited the riverbank.

## Route searches

The [pathfinding benchmark](../server/game/routes_test.go) starts at
(10,8). It measures one search in isolation.
The numbers are medians from three 400 ms runs on Windows with Go 1.27.5
and an i9-9900K. The first two builds use a 33 × 17 grid. The Lowmere
build uses a 33 × 29 grid. Only the last trip uses a character who has
opened the southern pass.

| Destination | 83258ef | b0076ce | Lowmere | Heap bytes at 83258ef | Heap bytes with Lowmere |
| --- | ---: | ---: | ---: | ---: | ---: |
| One step to (11,8) | 0.392 µs | 0.215 µs | 0.295 µs | 240 | 16 |
| East road to (32,8) | 81.92 µs | 15.95 µs | 17.07 µs | 54,360 | 352 |
| Exhaust reachable ground looking for a locked tile | 101.39 µs | 17.21 µs | 18.52 µs | 94,344 | 0 |
| Southeast corner at (32,28) | — | — | 64.65 µs | — | 704 |

The queue has one slot per tile, with a link to the earlier tile on
the route. A separate grid records visited cells. The heap column excludes
stack space for those arrays. Memory use grows with the map, so repeat
the test as regions grow. Movement still follows the same server tick.

```sh
go test ./server/game -run '^TestRouteChoice' -bench '^BenchmarkVillageRoutes$' -benchmem -benchtime 400ms -count=3
```

### Permanent obstacles and personal gates

On the same 33 × 29 map, the server now records static obstacles once
after validating the content catalog. Each search reads gate access from
the character’s journal once. Movement checks both cells of a run against
current access. The [route tests](../server/game/routes_test.go) compare
all 957 destinations for each of four combinations of open and closed
gates with a search that checks the original objects and stories directly.

These medians use the same benchmark command and machine as above.
The shorter searches have less work to save. The single step cost about
29 nanoseconds more in this run. Heap allocations stayed the same.

| Destination | 0fdec7d | Cached obstacles | Heap bytes per search |
| --- | ---: | ---: | ---: |
| One step to (11,8) | 0.302 µs | 0.331 µs | 16 |
| East road to (32,8) | 17.71 µs | 8.49 µs | 352 |
| Locked Starwell tile | 19.34 µs | 9.45 µs | 0 |
| Lowmere corner at (32,28) | 66.65 µs | 16.52 µs | 704 |

### Bellglass Hollow

Before Larkcross, the map fit a 43 × 29 rectangle and left the corners outside
the eastern chamber unused. The same command measured median time in
microseconds across three runs on the same machine. The first column
uses the expanded map before either optimization. The middle one
caches only static obstacles and the last one also reads the gate
states once per search. The test opens the two southern gates for the
Hollow trip and keeps Starwell closed.

| Destination | Direct checks | Cached terrain | Cached terrain and gates | Heap bytes |
| --- | ---: | ---: | ---: | ---: |
| One step | 0.533 | 0.450 | 0.461 | 16 |
| East road | 18.18 | 9.87 | 9.26 | 352 |
| Locked Starwell | 19.89 | 10.61 | 10.47 | 0 |
| Lowmere corner | 71.27 | 49.81 | 18.27 | 704 |
| Hollow corner at (42,27) | 88.41 | 65.50 | 20.31 | 896 |

The reference search checked 1,247 possible destinations under each of
six attainable gate combinations. All 7,482 results agreed on the exact
sequence of tiles or the lack of a route.

### Shorter queue entries

On the same Hollow map, the [route planner](../server/game/grid.go)
now uses three 16-bit integers for each queued tile. It copies a grid
that already marks permanent obstacles and a one-cell border. This
lets it skip occupied cells and positions outside the map before
checking personal access. The [reference search](../server/game/routes_test.go)
uses complete paths in a map and reads the original obstacles.
All 7,482 comparisons passed, including the choice between tied routes.

These are medians in microseconds for three fresh runs per version.
The middle column isolates the smaller entries. The last timing
column includes the padded grid. Heap bytes stayed the same.

| Destination | 828f093 | Smaller entries | Smaller entries and padded grid | Heap bytes |
| --- | ---: | ---: | ---: | ---: |
| One step | 0.460 | 0.134 | 0.162 | 16 |
| East road | 9.06 | 9.15 | 6.47 | 352 |
| Locked Starwell tile | 9.74 | 10.06 | 7.08 | 0 |
| Lowmere corner | 18.02 | 18.39 | 13.21 | 704 |
| Hollow corner | 19.91 | 20.20 | 14.40 | 896 |

Copying the grid cost a little time on a single step. Longer searches
benefited from skipping repeated checks. The server still advances
the game once every 250 ms and rechecks each step as the player moves.

### Larkcross routes

With the open town, the grid spans 56 × 29 cells. The server and
[reference search](../server/game/routes_test.go) agreed on all 9,744
destinations across six gate combinations, including the gaps outside
the map. Each successful route used one allocation for its result.
These are medians of three runs with `-benchtime=500ms` on Windows
with an i9-9900K. The release check ran on the same machine during
sampling. These times measure server route planning only.

| Destination from (10,8) | Time in µs | Heap bytes |
| --- | ---: | ---: |
| One step | 0.215 | 16 |
| East road to (32,8) | 7.51 | 352 |
| Locked Starwell tile | 11.94 | 0 |
| Lowmere corner | 18.03 | 704 |
| Hollow corner | 21.33 | 896 |
| Market Street to (55,8) | 11.41 | 768 |

## Server traffic

The [traffic test](../server/traffic_test.go) used the Hollow map,
16 loopback WebSockets and a fresh on-disk village. After synchronizing every reader,
it sampled 48 ticks at 250 ms each. Characters stood still for four ticks
and then walked in opposite directions, reversing every seven ticks.
Every reader checked identity, tick order and all 16 player positions.
Each of three paired runs delivered 768 updates per mode. Rates are
medians across those runs. The last row gives the range of 95th percentiles.

| Per 12-second sample | Full snapshots | [Motion enabled](../TECHNICAL_ARCHITECTURE.md#optional-motion-updates) |
| --- | ---: | ---: |
| Full states across all clients | 768 | 32 |
| Motion frames | 0 | 736 |
| JSON per client, KiB/s | 85.95 | 16.42 |
| Total JSON, MiB/s | 1.34 | 0.26 |
| 95th percentile interval between completed ticks, ms | 252–255 | 252–253 |

The smaller frames saved about 81% of payload bytes on this route.

In a second test eight players continued walking. The other eight
chopped three alders, mined three rocks, fished and picked herbs.
Every reader agreed on availability throughout the sample. Each gatherer
finished with one item and 10 XP in the corresponding skill. Walkers
received neither. The median data rate across three pairs fell by 72%.

| Walking and gathering over 12 seconds | Full snapshots | Motion enabled |
| --- | ---: | ---: |
| Full states across all clients | 768 | 112 |
| Motion frames | 0 | 656 |
| JSON per client, KiB/s | 86.52 | 24.54 |
| Total JSON, MiB/s | 1.35 | 0.38 |
| 95th percentile interval between completed ticks, ms | 252–253 | 253–262 |

These measurements count JSON text and its trailing newline. They exclude
transport framing. The sample uses Go clients on one machine. Frequent
inventory changes, cooldowns and combat can trigger more full updates.
The interval includes reading all 16 messages. It is not a measure of
network latency or rendering speed.

### Building the public player list

The server used to build and sort 16 copies of the same player list
on every tick in a full village. It now sorts the names and builds the
list once. Each socket can still finish writing an earlier tick. A new
tick gets its own list, and every recipient gets separate private data.

On a 16-player Hollow map with Rainchord available, the median heap
allocations across five runs were 419,072 bytes for independent views
and 342,272 bytes for a single broadcast. Both use the same player
sorting code. That saves **75 KiB per tick** in this test. Wall times
overlapped under concurrent workloads. The [comparison](../server/game/broadcast_test.go)
checks 480 serialized views and holds one frame through disconnect
and replacement of another player.

The separate snapshot benchmark constructs all 16 states without JSON
encoding, socket traffic or disk writes. With the Hollow map, the median
of three runs on the same Windows machine was 234 µs and 412,162 bytes
per batch. Timing varies with other work on the host.

```powershell
go test ./server/game -run '^TestBroadcast' -bench '^Benchmark(Broadcast16|Snapshots16)$' -benchmem -benchtime=600ms -count=5
$env:BELLWATER_TRAFFIC_TEST = '1'
try {
    go test ./server -run '^TestVillageTraffic16$' -count=3 -timeout 155s -v
    go test ./server -run '^TestVillageTraffic16Harvest$' -count=3 -timeout 155s -v
} finally {
    Remove-Item Env:BELLWATER_TRAFFIC_TEST
}
```

### Large village snapshots

The [server test](../server/game/crowded_test.go) constructs 16
online characters with full outfits, eleven completed stories, large
bank and bag stacks and 120,000 XP in each skill. Five players fight
different creatures and eleven gather wood. The server resolves
ten impacts on the same tick. One character has 50 offline friends.
The other 15 frames must omit their names.

The largest JSON message including the newline was **33,288 bytes**.
This includes the next unwarded pulse damage for each fight.
This is one measured case. The [Godot decoder](../tools/tests/crowded_check.gd)
checked that the player list, work in progress, contacts, quests,
skills and friends all survived decoding. Padding the message with
valid JSON whitespace exercised the UTF-8 size limit. The decoder
accepted 65,536 bytes and rejected 65,537.

Run from the repository root with Godot on PATH. The Go check also
works alone without the environment variables.

```powershell
$env:GODOT_BIN = (Get-Command godot).Source
$env:BELLWATER_CLIENT_TEST = '1'
go test ./server/game -run '^TestCrowdedJournalFrame$' -count=1 -v
```

## Repeat the test

From the repository root, with Godot available on the command line, run

```sh
godot --headless --path client --import
godot --windowed --resolution 1600x900 --disable-vsync --audio-driver Dummy --path client --script res://tests/perf_probe.gd -- --frames=240 --sky=630,clear
```

Use `--sky=1260,rain` for the second view. The probe prints JSON.
Headless rendering cannot measure GPU time.
For an ordinary session click **Graphics** in the village to cycle the
saved preset. A one-run override such as `--quality=low` goes after `--`.
The presets adjust render scale, grass, shadows, fog, light effects and
rain. The server uses the same timing and collision rules at every level.

For the three connected runs, use PowerShell with a fresh output path.
Each location produces one screenshot on Low and one on High. The log
reports frame time, GPU time and final video memory use for each preset.

```powershell
$env:GODOT_BIN = (Get-Command godot).Source
$env:BELLWATER_CLIENT_TEST = '1'
$env:BELLWATER_CROWD = '1'
$env:BELLWATER_CAPTURE = Join-Path $env:TEMP ("bellwater-" + [guid]::NewGuid() + ".png")
go test ./server -run 'TestClientLoop/(crowd|shore|cave)' -count=1 -timeout 6m -v
Remove-Item Env:BELLWATER_CROWD, Env:BELLWATER_CAPTURE, Env:BELLWATER_CLIENT_TEST
```
