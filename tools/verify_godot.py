"""Fail closed before extracting Godot archives in the build workflows."""
import argparse
import hashlib
import re
from pathlib import Path

# Godot 4.8-stable SHA512-SUMS.txt, independently pinned in source control.
# See docs/adr/0008-build-integrity-and-android-profiling.md for provenance.
PINS = {
    "Godot_v4.8-stable_linux.x86_64.zip":
        "3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bba1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b",
    "Godot_v4.8-stable_export_templates.tpz":
        "1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307",
}


def verify(archive, sums, pins=PINS):
    expected = pins.get(archive.name)
    if expected is None or not re.fullmatch(r"[0-9a-f]{128}", expected):
        raise ValueError(f"No valid pinned checksum for {archive.name}")
    # Require agreement with the upstream checksum list as well as the local pin.
    entries = []
    for line in sums.read_text(encoding="utf-8").splitlines():
        fields = line.split(maxsplit=1)
        if len(fields) == 2 and fields[1].lstrip("*") == archive.name:
            entries.append(fields[0].lower())
    if entries != [expected]:
        raise ValueError(f"Upstream checksum missing, duplicated or different: {archive.name}")
    with archive.open("rb") as stream:
        actual = hashlib.file_digest(stream, "sha512").hexdigest()
    if actual != expected:
        raise ValueError(f"Archive checksum mismatch: {archive.name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("sums", type=Path)
    args = parser.parse_args()
    try:
        verify(args.archive, args.sums)
    except (OSError, ValueError) as error:
        parser.exit(1, f"Verification failed: {error}\n")
    print(f"Verified SHA-512: {args.archive.name}")


if __name__ == "__main__":
    main()
