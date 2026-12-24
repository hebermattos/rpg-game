"""Set the Android CI export code to its stable base plus workflow run number."""
import argparse
import re
from pathlib import Path

PRESET = Path(__file__).resolve().parents[1] / "export_presets.cfg"
MAX_VERSION_CODE = 2_100_000_000


def update_version_code(source, run_number):
    if not re.fullmatch(r"[1-9][0-9]{0,9}", run_number):
        raise ValueError("Expected a positive workflow run number")
    matches = list(re.finditer(r"(?m)^version/code=([1-9][0-9]{0,9})$", source))
    if len(matches) != 1:
        raise ValueError("Expected exactly one Android version/code entry")
    match = matches[0]
    version_code = int(match[1]) + int(run_number)
    if version_code > MAX_VERSION_CODE:
        raise ValueError("Android version code exceeds the supported range")
    return source[:match.start()] + f"version/code={version_code}" + source[match.end():]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_number")
    args = parser.parse_args()
    try:
        PRESET.write_text(update_version_code(PRESET.read_text(), args.run_number))
    except (OSError, ValueError) as error:
        parser.exit(1, f"Version code update failed: {error}\n")


if __name__ == "__main__":
    main()
