"""Run actual iOS UI launch tests on an isolated simulator; no signing/upload."""

import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def simctl(*args):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True).strip()


def select_runtime(runtimes):
    candidates = [
        runtime for runtime in runtimes
        if runtime.get("isAvailable")
        and ".iOS-" in runtime["identifier"]
        and tuple(map(int, runtime["version"].split("."))) >= (27, 0)
    ]
    if not candidates:
        raise ValueError("No available iOS 27+ simulator runtime; launch gate cannot be skipped")
    return max(candidates, key=lambda item: tuple(map(int, item["version"].split("."))))


def main():
    runtime = select_runtime(json.loads(simctl("list", "runtimes", "--json"))["runtimes"])
    types = json.loads(simctl("list", "devicetypes", "--json"))["devicetypes"]
    iphones = [item for item in types if item["name"].startswith("iPhone")]
    if not iphones:
        raise ValueError("No iPhone simulator device type")
    output = Path(os.environ.get("RUNNER_TEMP", tempfile.gettempdir())) / "amir-launch"
    output.mkdir(parents=True, exist_ok=True)
    # Create our own empty sandbox; never erase a developer's existing simulator.
    device = simctl("create", "Amir launch gate", iphones[-1]["identifier"], runtime["identifier"])
    try:
        simctl("boot", device)
        subprocess.run(["xcrun", "simctl", "bootstatus", device, "-b"], check=True, timeout=300)
        subprocess.run(
            ["flutter", "build", "ios", "--simulator", "--debug", "--no-pub"],
            cwd=ROOT, check=True, timeout=1200,
        )
        subprocess.run([
            "xcodebuild", "test", "-workspace", "ios/Runner.xcworkspace",
            "-scheme", "Runner", "-configuration", "Debug",
            "-destination", f"platform=iOS Simulator,id={device}",
            "-derivedDataPath", str(output / "DerivedData"),
            "-resultBundlePath", str(output / "Launch.xcresult"),
            "-parallel-testing-enabled", "NO",
            "CODE_SIGNING_ALLOWED=NO",
        ], cwd=ROOT, check=True, timeout=1200)
    finally:
        # Only this script's newly created simulator is removed.
        subprocess.run(["xcrun", "simctl", "shutdown", device], check=False)
        subprocess.run(["xcrun", "simctl", "delete", device], check=False)


if __name__ == "__main__":
    main()
