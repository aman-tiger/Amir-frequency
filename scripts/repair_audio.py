"""Deterministic repairs for the 15 documented PCM defects.

Default is read-only. --apply requires a private backup directory outside the
repository. No downloads, playback, medical effects or third-party samples.
"""
import argparse
import array
from fractions import Fraction
import hashlib
import io
import json
import math
from pathlib import Path
import re
import sys
import wave

ROOT = Path(__file__).resolve().parents[1]
PURE_TONES = {
    "cellular_renewal", "body_harmony", "immune_support", "nerve_soothe",
    "tissue_repair", "deep_restoration", "complete_wellness",
}
LOOP_REPAIRS = {
    "amber_glow", "soft_twilight", "lunar_rhythm", "quiet_sanctuary",
    "azure_stillness", "silk_comfort", "flowing_consciousness", "cosmic_connection",
}
RATE = 44100
AMPLITUDE = 0.6  # Same peak ceiling as the original assets, not a loudness boost.


def catalog():
    source = (ROOT / "lib/core/data/tracks_data.dart").read_text()
    entries = re.findall(
        r"id: '([^']+)',\s*name: '[^']+',\s*frequency: ([\d.]+)", source
    )
    result = {key: Fraction(value) for key, value in entries}
    if len(entries) != 42 or len(result) != 42:
        raise ValueError("Unexpected catalog; review signal contract before repair")
    return result


def synthesize(frequency, pure=False):
    """Two-channel periodic PCM; binaural Hz is a difference, not a low tone."""
    left = frequency if pure else Fraction(220)
    right = frequency if pure else left + frequency
    # Every channel must complete an integer number of cycles. Never append a
    # duplicate endpoint: the wrap is one ordinary sample step, not a zero gap.
    seconds = math.lcm(left.denominator, right.denominator)
    seconds *= max(1, math.ceil(2 / seconds))
    frames = RATE * seconds
    samples = array.array("h")
    scale = AMPLITUDE * 32767
    for index in range(frames):
        samples.extend((
            round(scale * math.sin(2 * math.pi * float(left) * index / RATE)),
            round(scale * math.sin(2 * math.pi * float(right) * index / RATE)),
        ))
    if sys.byteorder != "little":
        samples.byteswap()
    output = io.BytesIO()
    with wave.open(output, "wb") as audio:
        audio.setparams((2, 2, RATE, frames, "NONE", "not compressed"))
        audio.writeframes(samples.tobytes())
    return output.getvalue()


def repair(backup_dir=None):
    frequencies = catalog()
    changes = []
    for track_id in sorted(PURE_TONES | LOOP_REPAIRS):
        path = ROOT / "assets/audio" / f"{track_id}.wav"
        old = path.read_bytes()
        new = synthesize(frequencies[track_id], track_id in PURE_TONES)
        changes.append((path, old, new))
    report = {
        "generator": "scripts/repair_audio.py",
        "license": "Own mathematical sine synthesis; no third-party recordings.",
        "semantics": {
            "pure": "Identical L/R channels at the displayed tone frequency.",
            "binaural": "L=220 Hz; R=220 Hz plus the displayed channel difference.",
        },
        "rate": RATE,
        "amplitude": AMPLITUDE,
        "files": [{
            "id": path.stem,
            "kind": "pure" if path.stem in PURE_TONES else "binaural",
            "display_hz": float(frequencies[path.stem]),
            "before_sha256": hashlib.sha256(old).hexdigest(),
            "after_sha256": hashlib.sha256(new).hexdigest(),
            "before_bytes": len(old),
            "after_bytes": len(new),
        } for path, old, new in changes],
    }
    if backup_dir is not None:
        backup_dir = backup_dir.expanduser().resolve()
        if backup_dir == ROOT or ROOT in backup_dir.parents:
            raise ValueError("Originals backup must be outside the repository")
        backup_dir.mkdir(parents=True, mode=0o700, exist_ok=False)
        backup_dir.chmod(0o700)
        # Finish the entire backup before replacing any source file.
        for path, old, _ in changes:
            (backup_dir / path.name).write_bytes(old)
        (backup_dir / "manifest.json").write_text(json.dumps(report, indent=2) + "\n")
        for path, old, new in changes:
            if path.read_bytes() != old:
                raise ValueError(f"Concurrent audio edit: {path.name}")
            path.write_bytes(new)
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--backup-dir", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    if args.apply != (args.backup_dir is not None):
        parser.error("--apply and --backup-dir must be supplied together")
    result = repair(args.backup_dir if args.apply else None)
    output = json.dumps(result, indent=2) + "\n"
    if args.report:
        args.report.write_text(output)
    else:
        print(output)
