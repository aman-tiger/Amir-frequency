"""The shared check command must not hide failures or perform a deployment."""
import importlib.util
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("checks", ROOT / "scripts/checks.py")
checks = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checks)


class RunnerContract(unittest.TestCase):
    def test_nonzero_exit_is_propagated(self):
        with patch.object(checks.subprocess, "run",
                          return_value=subprocess.CompletedProcess(["fake"], 7)), patch("builtins.print"):
            with self.assertRaises(SystemExit) as raised:
                checks.run(["fake"])
            self.assertEqual(raised.exception.code, 7)

    def test_complete_pipeline_has_tests_and_no_deploy_commands(self):
        with patch.object(checks, "run") as run, patch("builtins.print"):
            checks.main()
        commands = [call.args[0] for call in run.call_args_list]
        self.assertIn(["flutter", "test", "--no-pub", "--reporter", "expanded"], commands)
        self.assertIn(["flutter", "analyze", "--no-pub"], commands)
        self.assertIn(["node", "node_modules/typescript/bin/tsc", "--noEmit"], commands)
        self.assertTrue(any(command[:2] == ["node", "--test"] for command in commands))
        for command in commands:
            self.assertFalse({"deploy", "push", "build", "upload"} & set(command))
