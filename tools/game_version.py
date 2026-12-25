"""Increment the patch component of the game's committed version."""

import re
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1] / "project.godot"
VERSION_ENTRY = re.compile(r'config/version="(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"')


def bump_patch(source):
    lines = source.splitlines(keepends=True)
    entries = [i for i, line in enumerate(lines)
               if re.match(r"^[ \t]*config/version[ \t]*=", line)]
    if len(entries) != 1:
        raise ValueError("Expected exactly one config/version entry")
    index = entries[0]
    line = lines[index]
    entry = line.rstrip("\r\n")
    version = VERSION_ENTRY.fullmatch(entry)
    if version is None:
        raise ValueError("Expected a numeric MAJOR.MINOR.PATCH game version")
    major, minor, patch = version.groups()
    updated = f"{major}.{minor}.{int(patch) + 1}"
    lines[index] = f'config/version="{updated}"' + line[len(entry):]
    return "".join(lines), updated


def main():
    try:
        source = PROJECT.read_bytes().decode("utf-8")
        updated_source, version = bump_patch(source)
        PROJECT.write_bytes(updated_source.encode("utf-8"))
    except (OSError, ValueError) as error:
        raise SystemExit(f"Game version update failed: {error}") from error
    print(version)


if __name__ == "__main__":
    main()
