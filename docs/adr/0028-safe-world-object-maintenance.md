# ADR 0028: Safe world-object maintenance

## Status

Accepted; extends ADR 0027 without changing the save format.

## Context

Copy-on-write segmented saves create new immutable objects when maps change.
Old generations and interrupted checkpoint writes can leave objects that no
published header refers to. Retaining them indefinitely increases disk usage
as a world grows. Deleting by age, modification date or generation number is
unsafe because roots can share the same immutable objects.

## Decision

After a successful atomic version-2 checkpoint, attach the published root to
the active session and run best-effort slot-local garbage collection, using
the same thread and single-writer model as checkpoint publication.

Read the primary and optional backup headers using the bounded JSON reader,
validate game identity and supported generation metadata, and retain their
exact content fingerprints. A version-1 header has no object references.
Include the active session root if it belongs to the same slot, even if it
is not published. A header with invalid gameplay data but readable generation
metadata still protects its referenced objects.

Traverse every nonempty protected root; verify object hashes, node shapes,
branch routing and depth. Mark every reachable object on disk in a private,
temporary `.gc_marks/` directory partitioned by the hash prefix. Use no
world-sized in-memory mark index. Start every pass with fresh scratch marks.
Do not begin object deletion if any root is incomplete, any mark operation
fails or the generation fingerprints or active root have changed.

Stream the slot's hash buckets and select at most 128 physical files per
automatic pass. Only canonical 64-character lowercase SHA-256 filenames in
their matching two-character bucket are eligible. Reclaim unmarked JSON
objects and mirrors and abandoned object temporaries; never remove the
published objects of marked hashes, headers, unknown filenames or links.
Recheck protected generation metadata before sweeping and before deleting
each new bucket; recheck path and marker safety before each removal.
Scratch cleanup only removes recognized scratch markers and their directories;
foreign data in that namespace prevents a pass.

An interrupted marking phase cannot authorize deletion in a subsequent
pass. An interrupted sweep leaves some unreachable objects for future
passes, without making the checkpoint depend on successful garbage
collection. No maintenance runs on a failed checkpoint or on loading.
Version-1 import and previous-generation recovery remain unchanged.

## Consequences

Physical obsolete-file deletion work and candidate memory are bounded per
pass. Reachability verification, disk-backed marking and directory scans
still require I/O proportional to saved progress and scanned entries; mark
files also consume temporary disk space. Subsequent successful saves retry
incomplete cleanup. Storage does not become independent of legitimate
accumulated progress. No Android device benchmark has been performed.

This is not a concurrent-writer protocol. External modification of save
directories during maintenance, or simultaneous writers to one slot, is
unsupported. Manual backups should copy the entire slot while the game is
closed. Mirrors, atomic publication and garbage collection do not guarantee
recovery from hardware-level data loss.
