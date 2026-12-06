"""Real PCM checks, not fake-player tests or proof of subjective/device quality."""
import array
from fractions import Fraction
import hashlib
import importlib.util
import io
import math
from pathlib import Path
import sys
import unittest
import wave

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("repair_audio", ROOT / "scripts/repair_audio.py")
repair = importlib.util.module_from_spec(spec)
spec.loader.exec_module(repair)


def pcm(data):
    with wave.open(io.BytesIO(data)) as audio:
        if audio.getnchannels() != 2 or audio.getsampwidth() != 2:
            raise ValueError("Expected stereo PCM16")
        samples = array.array("h", audio.readframes(audio.getnframes()))
        if sys.byteorder != "little":
            samples.byteswap()
        return audio.getframerate(), samples[::2], samples[1::2]


def measured_hz(samples, rate):
    crossings = []
    for i in range(1, len(samples)):
        if samples[i - 1] <= 0 < samples[i]:
            crossings.append(i - 1 - samples[i - 1] / (samples[i] - samples[i - 1]))
    if len(crossings) < 2:
        raise ValueError("Not enough cycles")
    return rate * (len(crossings) - 1) / (crossings[-1] - crossings[0])


class AudioSignalTests(unittest.TestCase):
    def test_every_catalog_frequency_and_channel_semantics(self):
        for track_id, displayed in repair.catalog().items():
            with self.subTest(track=track_id):
                rate, left, right = pcm((ROOT / "assets/audio" / f"{track_id}.wav").read_bytes())
                left_hz = measured_hz(left, rate)
                right_hz = measured_hz(right, rate)
                if track_id in repair.PURE_TONES:
                    self.assertAlmostEqual(left_hz, float(displayed), delta=0.01)
                    self.assertEqual(left, right)
                else:
                    self.assertAlmostEqual(left_hz, 220, delta=0.01)
                    self.assertAlmostEqual(right_hz - left_hz, float(displayed), delta=0.01)
                for samples in (left, right):
                    self.assertLess(max(abs(v) for v in samples), 32767)
                    self.assertLess(abs(sum(samples) / len(samples)) / 32768, 0.005)
                    self.assertGreater(math.sqrt(sum(v * v for v in samples) / len(samples)) / 32768, 0.1)

    def test_repaired_files_are_reproducible_periodic_signals(self):
        for track_id in repair.PURE_TONES | repair.LOOP_REPAIRS:
            with self.subTest(track=track_id):
                data = (ROOT / "assets/audio" / f"{track_id}.wav").read_bytes()
                expected = repair.synthesize(
                    repair.catalog()[track_id], track_id in repair.PURE_TONES
                )
                self.assertEqual(hashlib.sha256(data).digest(), hashlib.sha256(expected).digest())
                rate, left, right = pcm(data)
                for channel in (left, right):
                    hz = measured_hz(channel, rate)
                    cycles = len(channel) * hz / rate
                    self.assertAlmostEqual(cycles, round(cycles), delta=0.001)
                    # A periodic sine's wrap is an ordinary adjacent-sample step.
                    max_step = max(abs(b - a) for a, b in zip(channel, channel[1:]))
                    self.assertLessEqual(abs(channel[0] - channel[-1]), max_step + 2)
                    self.assertLessEqual(
                        abs(channel[0] - 2 * channel[-1] + channel[-2]),
                        32768 * (2 * math.pi * hz / rate) ** 2 + 4,
                    )

    def test_generation_does_not_invent_a_low_frequency_binaural_tone(self):
        rate, left, right = pcm(repair.synthesize(Fraction("4.8")))
        self.assertAlmostEqual(measured_hz(left, rate), 220, delta=0.01)
        self.assertAlmostEqual(measured_hz(right, rate), 224.8, delta=0.01)


if __name__ == "__main__":
    unittest.main()
