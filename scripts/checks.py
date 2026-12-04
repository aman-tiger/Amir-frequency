"""One local, non-deploying entry point for all repository checks."""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def run(command, directory=ROOT):
    print(f"\n[{directory.relative_to(ROOT) or '.'}] {' '.join(command)}", flush=True)
    result = subprocess.run(command, cwd=directory, check=False)
    if result.returncode:
        raise SystemExit(result.returncode)


def main():
    # The standalone plugin needs its own package context, not analyzer excludes.
    if not (ROOT / "source_base/.dart_tool/package_config.json").exists():
        run(["flutter", "pub", "get", "--offline"], ROOT / "source_base")
    run(["flutter", "test", "--no-pub", "--reporter", "expanded"])
    run(["flutter", "analyze", "--no-pub"])
    run([sys.executable, "-m", "unittest", "discover", "-s", "test", "-p", "*_test.py"])
    run(["flutter", "test", "--no-pub"], ROOT / "source_base")
    # Run tsc via node: downloaded node_modules may have lost executable bits.
    run(["node", "node_modules/typescript/bin/tsc", "--noEmit"], ROOT / "functions")
    node_tests = sorted(str(p.relative_to(ROOT / "functions"))
                        for p in (ROOT / "functions/test").glob("*.test.cjs"))
    if not node_tests:
        raise SystemExit("No function tests found")
    run(["node", "--test", *node_tests], ROOT / "functions")
    print("\nAll local checks passed. Device, purchases and deployment were NOT run.", flush=True)


if __name__ == "__main__":
    main()
