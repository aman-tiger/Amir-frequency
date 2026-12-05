"""Run actual iOS UI launch tests on an isolated simulator; no signing/upload."""

import json
import os
import re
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
    return max(candidates, key=lambda item: (
        item["version"] == "27.2", tuple(map(int, item["version"].split("."))),
    ))


def compatible_device_types(runtime, device_types):
    parts = [int(part) for part in runtime["version"].split(".")]
    parts += [0] * (3 - len(parts))
    version = (parts[0] << 16) | (parts[1] << 8) | parts[2]
    supported = runtime.get("supportedDeviceTypes")
    supported_ids = {item["identifier"] for item in supported} if supported is not None else None
    candidates = [
        item for item in device_types
        if item["name"].startswith("iPhone")
        and item.get("minRuntimeVersion", 0xFFFFFFFF) <= version
        <= item.get("maxRuntimeVersion", -1)
        and (supported_ids is None or item["identifier"] in supported_ids)
    ]
    if not candidates:
        raise ValueError("No iPhone device type compatible with selected runtime")
    # Prefer a conventional phone; version bounds alone do not guarantee that
    # special device profiles (e.g. Duo) are supported by this runtime image.
    preferred = ["iPhone 17 Pro", "iPhone 16 Pro", "iPhone 15 Pro"]
    return sorted(candidates, key=lambda item: (
        0 if re.fullmatch(r"iPhone \d+(?: Pro)?(?: Max| Plus)?", item["name"]) else 1,
        preferred.index(item["name"]) if item["name"] in preferred else len(preferred),
        -item["minRuntimeVersion"], item["name"],
    ))


def select_device_type(runtime, device_types):
    return compatible_device_types(runtime, device_types)[0]


def create_device(runtime, device_types):
    for item in compatible_device_types(runtime, device_types):
        print(f"Trying {item['name']} on iOS {runtime['version']}", flush=True)
        try:
            result = subprocess.run(
                ["xcrun", "simctl", "create", "Amir launch gate",
                 item["identifier"], runtime["identifier"]],
                text=True, capture_output=True, check=True,
            )
        except subprocess.CalledProcessError as error:
            if "Incompatible device" not in (error.stderr or ""):
                raise
            # Creation failed; no simulator exists to delete. Try the next
            # compatible profile, not a different/older OS or a skipped test.
            continue
        return result.stdout.strip()
    raise ValueError("Runtime rejected every candidate iPhone; launch gate cannot be skipped")


def create_test_device(runtimes, device_types):
    remaining = list(runtimes)
    while remaining:
        try:
            runtime = select_runtime(remaining)
        except ValueError:
            break
        remaining.remove(runtime)
        try:
            return runtime, create_device(runtime, device_types)
        except ValueError as error:
            print(f"Runtime {runtime['identifier']} rejected: {error}", flush=True)
    raise ValueError("No usable iOS27+ runtime/iPhone pair; launch gate cannot be skipped")


def main():
    runtimes = json.loads(simctl("list", "runtimes", "--json"))["runtimes"]
    types = json.loads(simctl("list", "devicetypes", "--json"))["devicetypes"]
    # Only public simulator metadata, never credentials or full environment.
    print(json.dumps({
        "runtimes": [{key: runtime.get(key) for key in [
            "identifier", "version", "isAvailable", "supportedDeviceTypes",
        ]} for runtime in runtimes],
        "phones": [{key: item.get(key) for key in [
            "name", "identifier", "minRuntimeVersion", "maxRuntimeVersion",
        ]} for item in types if item["name"].startswith("iPhone")],
    }), flush=True)
    output = Path(os.environ.get("RUNNER_TEMP", tempfile.gettempdir())) / "amir-launch"
    output.mkdir(parents=True, exist_ok=True)
    # Create our own empty sandbox; never erase a developer's existing simulator.
    runtime, device = create_test_device(runtimes, types)
    try:
        # Generate Flutter settings and install Pods, without compiling Runner
        # twice into different DerivedData directories.
        subprocess.run(
            ["flutter", "build", "ios", "--simulator", "--debug", "--no-pub", "--config-only"],
            cwd=ROOT, check=True, timeout=1200,
        )
        simctl("boot", device)
        boot = subprocess.run(
            ["xcrun", "simctl", "bootstatus", device, "-b"],
            check=True, timeout=300, capture_output=True, text=True,
        )
        print(boot.stdout, flush=True)
        if "Data Migration Failed" in boot.stdout + boot.stderr:
            raise ValueError("Simulator data migration failed; not a valid launch test device")
        subprocess.run([
            "xcodebuild", "test", "-workspace", "ios/Runner.xcworkspace",
            "-scheme", "Runner", "-configuration", "Debug",
            "-destination", f"platform=iOS Simulator,id={device}",
            "-derivedDataPath", str(output / "DerivedData"),
            "-resultBundlePath", str(output / "Launch.xcresult"),
            "-parallel-testing-enabled", "NO",
            "-jobs", "2",
            "ARCHS=arm64",
            "ONLY_ACTIVE_ARCH=YES",
            "COMPILER_INDEX_STORE_ENABLE=NO",
            "CODE_SIGNING_ALLOWED=NO",
        ], cwd=ROOT, check=True, timeout=5400)
    finally:
        # Only this script's newly created simulator is removed.
        subprocess.run(["xcrun", "simctl", "shutdown", device], check=False)
        subprocess.run(["xcrun", "simctl", "delete", device], check=False)


if __name__ == "__main__":
    main()
