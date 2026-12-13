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

This is one short run of the environment without players or a HUD.
It does not establish a minimum GPU or expected multiplayer frame rate.
A crowded street, shoreline, dungeon, rain, startup and memory use need
separate measurements. Compare the same camera and weather on each device.

## Repeat the test

From the repository root, with Godot available on the command line, run

```sh
godot --headless --path client --import
godot --windowed --resolution 1600x900 --disable-vsync --audio-driver Dummy --path client --script res://tests/perf_probe.gd -- --frames=240 --sky=630,clear
```

The probe prints JSON. Headless rendering cannot measure GPU time.
For an ordinary session click **Graphics** in the village to cycle the
saved preset. A one-run override such as `--quality=low` goes after `--`.
The presets adjust render scale, grass, shadows, fog, light effects and
rain. The server uses the same timing and collision rules at every level.
