# Android performance baseline

Use an installed debug APK on the same physical device, Android version,
refresh rate and build type for every comparison. Enable USB debugging and
authorize the host in the usual Android developer-options flow. Install
Android SDK Platform Tools and Python 3.11 or newer on the host; no additional
Python dependencies are needed. Keep the screen on, disconnect unnecessary
debuggers and background workloads, and note the device temperature and build
commit. The commands do not clear application data.

## Startup and memory

Run from the repository root:

```sh
mkdir -p build/profiles
python tools/profile_android.py startup --package com.hebermattos.lastadventure --samples 5 > build/profiles/startup.json
```

**The startup mode force-stops the selected app before each launch.** Do not
run it during a session you want to preserve. It resolves the installed
launcher activity rather than assuming its class name. Use `--serial` when
multiple devices are attached. This is process-cold startup; the OS file
cache is not cleared. Android's activity `TotalTime` does not guarantee the
first interactive game frame.

Start the game manually, then sample memory without restarting at each
existing gameplay stage:

```sh
python tools/profile_android.py sample --package com.hebermattos.lastadventure --samples 10 > build/profiles/village.json
python tools/profile_android.py sample --package com.hebermattos.lastadventure --samples 10 > build/profiles/battle.json
```

Collect separate reports at party selection, village, healer, exterior and
combat. Repeat after returning to the village several times to look for
sustained memory growth. Reports include individual samples, median PSS
in KiB, highest observed sample and device model/Android version. They are
local files; keep them out of commits unless deliberately publishing a
sanitized benchmark. PSS includes proportional shared memory; it is not
Godot heap size or a continuous peak.

## Frame time and responsiveness

For an instrumented debug session, use the
[Godot debugger and profiler](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/overview_of_debugging_tools.html)
on a connected device. Record frame time, process time, rendering time and
FPS at the same gameplay stages, for a fixed 30-second interval. Include
movement, transitions and at least one existing combat animation. The
profiler itself adds overhead, so keep its results separate from normal
runs. A 60 FPS target corresponds to 16.67 ms per frame; a 30 FPS target
corresponds to 33.33 ms. These are reference budgets, not measured results.

Compare medians, slow frames and repeated-transition memory on the same
hardware. Investigate sustained regressions before expanding the demo.
See [Android memory tools](https://developer.android.com/topic/performance/memory/guide/tools-overview)
for interpreting PSS. This host tool does not measure FPS directly.

## Headless regression baseline (no device required)

Run `godot --headless --path . --script tools/profile_gameplay.gd` from the
repository root. This seed-fixed benchmark warms up once, then reports the
median of five samples of 2,000 NPC ticks and 200 nine-enemy battles. It
reports the total combat action count to help detect workload changes and
the Godot static heap observed before and after the run. Use the same
Godot build and host, run serially with no other profiling or test processes,
and repeat if the results fluctuate. Preserve the workload script when
comparing revisions. The heap values are snapshots, not a peak or process
RSS, and the simulation omits rendering, touch input and Android-specific
overhead. Do not interpret these numbers as device FPS or PSS.
