"""Measure an installed Android game's process-cold launch and memory via ADB."""
import argparse
import json
import re
import statistics
import subprocess
import time

PACKAGE = re.compile(r"[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)+")
ACTIVITY = re.compile(r"[A-Za-z0-9_.]+")


def validate_package(value):
    if not PACKAGE.fullmatch(value):
        raise argparse.ArgumentTypeError("Expected an Android package identifier")
    return value


def launch_component(output, package):
    for line in reversed(output.splitlines()):
        app, slash, activity = line.strip().partition("/")
        if slash and app == package and ACTIVITY.fullmatch(activity):
            return f"{app}/{activity}"
    raise ValueError("Could not resolve the installed launcher activity")


def startup_ms(output):
    if not re.search(r"(?m)^Status:\s+ok\s*$", output):
        raise ValueError("Android did not report a successful activity start")
    match = re.search(r"(?m)^TotalTime:\s+(\d+)\s*$", output)
    if not match or int(match[1]) <= 0:
        raise ValueError("Android did not provide a positive launch duration")
    return int(match[1])


def memory_kib(output):
    # Modern App Summary or older table format (first column is total PSS).
    match = re.search(r"(?m)^\s*TOTAL PSS:\s*(\d+)\b", output)
    if not match:
        match = re.search(r"(?m)^\s*TOTAL\s+(\d+)\s+", output)
    if not match or int(match[1]) <= 0:
        raise ValueError("Android did not provide a positive PSS total")
    return int(match[1])


def adb_command(serial, *args):
    command = ["adb"]
    if serial:
        command.extend(["-s", serial])
    return subprocess.run(
        [*command, *args], check=True, capture_output=True, text=True, timeout=60
    ).stdout.strip()


def profile(adb, package, mode, samples, settle, interval, sleep=time.sleep):
    launches, memory = [], []
    if mode == "startup":
        component = launch_component(adb(
            "shell", "cmd", "package", "resolve-activity", "--brief",
            "-a", "android.intent.action.MAIN", "-c",
            "android.intent.category.LAUNCHER", package
        ), package)
    for index in range(samples):
        if mode == "startup":
            adb("shell", "am", "force-stop", package)
            launches.append(startup_ms(adb("shell", "am", "start", "-W", "-n", component)))
            sleep(settle)
        pids = adb("shell", "pidof", package).split()
        if len(pids) != 1 or not pids[0].isdigit():
            raise ValueError("Expected one running game process")
        memory.append(memory_kib(adb("shell", "dumpsys", "meminfo", pids[0])))
        if index + 1 < samples:
            sleep(interval)
    report = {
        "package": package,
        "mode": mode,
        "device_model": adb("shell", "getprop", "ro.product.model"),
        "android_version": adb("shell", "getprop", "ro.build.version.release"),
        "sample_count": samples,
        "pss_kib": memory,
        "median_pss_kib": statistics.median(memory),
        "peak_sample_pss_kib": max(memory),
    }
    if launches:
        report.update(launch_ms=launches, median_launch_ms=statistics.median(launches),
                      settle_seconds=settle)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["startup", "sample"],
                        help="startup force-stops and relaunches the app; sample leaves it running")
    parser.add_argument("--package", required=True, type=validate_package)
    parser.add_argument("--serial", help="ADB device serial if multiple devices are connected")
    parser.add_argument("--samples", type=int, default=5)
    parser.add_argument("--settle", type=float, default=3.0)
    parser.add_argument("--interval", type=float, default=2.0)
    args = parser.parse_args()
    if not 1 <= args.samples <= 60 or not 0 <= args.settle <= 60 or not 0 <= args.interval <= 60:
        parser.error("samples must be 1–60; settle and interval must be 0–60 seconds")
    try:
        report = profile(lambda *parts: adb_command(args.serial, *parts),
                         args.package, args.mode, args.samples, args.settle, args.interval)
    except (OSError, subprocess.SubprocessError, ValueError) as error:
        parser.exit(1, f"Profiling failed: {error}\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
