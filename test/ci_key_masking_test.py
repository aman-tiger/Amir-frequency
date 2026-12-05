"""Exercise the real CI preparation block using synthetic data only."""

import base64
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


ROOT = Path(__file__).resolve().parents[1]


class CIKeyMaskingTest(unittest.TestCase):
    def run_prepare(self, value):
        workflow = (ROOT / ".github/workflows/build.yml").read_text()
        block = workflow.split("      - name: Prepare iOS API Key\n", 1)[1]
        block = block.split("      - name: Upload to TestFlight\n", 1)[0]
        script = textwrap.dedent(block.split("        run: |\n", 1)[1])
        with tempfile.TemporaryDirectory() as directory:
            env_file = Path(directory) / "github-env"
            env = {
                **os.environ,
                "IOS_API_STORE_KEY_BASE64": base64.b64encode(value.encode()).decode(),
                "GITHUB_ENV": str(env_file),
            }
            result = subprocess.run(
                ["bash", "-e", "-o", "pipefail", "-c", script],
                env=env, capture_output=True, text=True,
            )
            return result, env_file.read_text() if env_file.exists() else ""

    def test_decoded_multiline_value_is_masked_before_following_steps(self):
        fake = "-----BEGIN SYNTHETIC KEY-----\nFAKE_ONLY_NOT_A_KEY\n-----END SYNTHETIC KEY-----"
        result, contents = self.run_prepare(fake)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        lines = result.stdout.splitlines()
        self.assertTrue(all(line.startswith("::add-mask::") for line in lines))
        self.assertIn("::add-mask::" + fake.replace("\n", "%0A"), lines)
        for line in fake.splitlines():
            self.assertIn("::add-mask::" + line, lines)
        self.assertEqual(contents, "IOS_API_KEY_CONTENT<<EOF\n" + fake + "\nEOF\n")

    def test_empty_value_fails_without_export(self):
        result, contents = self.run_prepare("")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("API key is empty", result.stdout)
        self.assertEqual(contents, "")


if __name__ == "__main__":
    unittest.main()
