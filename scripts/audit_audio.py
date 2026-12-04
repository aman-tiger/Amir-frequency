"""Read-only PCM/asset audit. No audio is played or modified."""
import argparse
import array
import hashlib
import json
import math
import sys
import wave
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def audit():
    files = []
    duplicates = defaultdict(list)
    for path in sorted((ROOT / "assets/audio").iterdir()):
        if not path.is_file():
            continue
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        duplicates[digest].append(path.name)
        record = {"file": path.name, "bytes": path.stat().st_size, "sha256": digest}
        if path.suffix == ".wav":
            with wave.open(str(path)) as audio:
                record.update(channels=audio.getnchannels(), rate=audio.getframerate(),
                              sample_bytes=audio.getsampwidth(), frames=audio.getnframes())
                if audio.getsampwidth() != 2:
                    raise ValueError(f"Expected 16-bit PCM: {path.name}")
                samples = array.array("h", audio.readframes(audio.getnframes()))
                if sys.byteorder != "little":
                    samples.byteswap()
                record["seconds"] = record["frames"] / record["rate"]
                channel_reports = []
                for index in range(record["channels"]):
                    channel = samples[index::record["channels"]]
                    channel_reports.append({
                        "rms": round(math.sqrt(sum(v * v for v in channel) / len(channel)) / 32768, 6),
                        "peak": round(max(abs(v) for v in channel) / 32768, 6),
                        "loop_seam_step": round(abs(channel[0] - channel[-1]) / 32768, 6),
                    })
                record["levels"] = channel_reports
        files.append(record)
    return {
        "note": "Static PCM checks only; does not verify perceived frequency, native decoding or loop quality.",
        "files": files,
        "identical_groups": [names for names in duplicates.values() if len(names) > 1],
        "duplicate_bytes": sum(next(f["bytes"] for f in files if f["file"] == names[0]) *
                               (len(names) - 1) for names in duplicates.values()),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    report = json.dumps(audit(), ensure_ascii=False, indent=2)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(report + "\n")
    else:
        print(report)
