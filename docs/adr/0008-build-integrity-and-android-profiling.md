# ADR 0008: Build integrity and Android profiling

## Status

Accepted.

## Decision

- Pin each GitHub Action to the full commit resolved from its existing major
  version (checkout v4, setup-python v5, setup-java v5, upload-artifact v4).
  Updating these commits requires review. Keep the workflow triggers unchanged.
- Pin the Godot 4.8 Linux editor and export template SHA-512 values in
  `tools/verify_godot.py`. Before either archive is extracted, require its
  digest to agree with both the checked-in pin and the corresponding exact
  filename in the upstream release's SHA512-SUMS.txt. Missing, duplicate or
  differing entries fail closed. Retain the existing Android SDK checksum.
- Add a host-only Android profiling tool with no runtime instrumentation,
  external telemetry or new dependency. It measures repeated process-cold
  launches and sampled proportional set size (PSS); it can also sample a
  running game without restarting it.

## Provenance

Action commits were resolved from the respective official GitHub repositories.
The Godot SHA-512 values were recovered from the
[gPTY build notes](https://gpty.dev/docs/roadmap/details/build/), which record
the upstream checksum list; the editor digest was independently corroborated
by a second published download verification. The official
[Godot 4.8 release](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable)
checksum list was not directly readable in the development environment. Both
workflows therefore require exact agreement with that upstream list at build
time; no archive is extracted on disagreement. An actual cloud download and
verification were not performed during local development.

## Consequences

The integrity check adds one small upstream checksum download to each job.
The expected digests are deliberately fixed rather than trusted solely from
a mutable download. Dependency pins must be revised when Godot changes.
SDK packages, JDK patches, runner images and transitive Python dependencies
are not fully locked by this change.

The profiler is a repeatable measurement method, not a device performance
benchmark result. Launch timing is Android's reported activity duration,
not necessarily the time until gameplay is interactive. Memory is sampled PSS,
not an exhaustive peak measurement. Frame timing requires a separate
Godot remote-profiler or system trace session; no APK or device was available
to run those measurements in development.
