import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from tools.game_version import bump_patch

ROOT = Path(__file__).resolve().parents[1]


class GameVersionTest(unittest.TestCase):
    def test_patch_increment_preserves_other_settings(self):
        source = 'config_version=5\r\n[application]\r\nconfig/version="0.1.9"\r\nconfig/name="Demo"\r\n'
        updated, version = bump_patch(source)
        self.assertEqual("0.1.10", version)
        self.assertEqual(source.replace('"0.1.9"', '"0.1.10"'), updated)
        self.assertEqual("2.3.101", bump_patch('config/version="2.3.100"')[1])

    def test_invalid_or_duplicate_version_rejected(self):
        for source in [
            'config_version=5\n',
            'config/version="0.1"\n',
            'config/version="00.1.0"\n',
            'config/version="0.1.0-beta"\n',
            'config/version="0.1.0"\nconfig/version="0.1.1"\n',
            'config/version="0.1.0"\nconfig/version=invalid\n',
        ]:
            with self.subTest(source=source), self.assertRaises(ValueError):
                bump_patch(source)

    def test_publish_only_tested_head_and_skip_reruns(self):
        def run(cwd, *args, check=True):
            return subprocess.run(args, cwd=cwd, check=check, text=True,
                                  capture_output=True)

        with tempfile.TemporaryDirectory() as directory:
            parent = Path(directory)
            remote = parent / "origin.git"
            checkout = parent / "checkout"
            run(parent, "git", "init", "--bare", "-b", "main", str(remote))
            run(parent, "git", "clone", str(remote), str(checkout))
            run(checkout, "git", "config", "user.name", "Test")
            run(checkout, "git", "config", "user.email", "test@example.invalid")
            (checkout / "tools").mkdir()
            for name in ("game_version.py", "publish_game_version.sh"):
                shutil.copy(ROOT / "tools" / name, checkout / "tools" / name)
            (checkout / "project.godot").write_text('config/version="0.1.0"\n')
            run(checkout, "git", "add", ".")
            run(checkout, "git", "commit", "-m", "Initial version")
            run(checkout, "git", "push", "origin", "main")
            tested = run(checkout, "git", "rev-parse", "HEAD").stdout.strip()

            run(checkout, "bash", "tools/publish_game_version.sh", tested)
            latest = run(remote, "git", "rev-parse", "main").stdout.strip()
            self.assertNotEqual(tested, latest)
            self.assertEqual('config/version="0.1.1"\n', (checkout / "project.godot").read_text())
            message = run(remote, "git", "log", "-1", "--format=%s").stdout
            self.assertIn("[skip ci]", message)
            self.assertEqual("project.godot", run(remote, "git", "diff-tree", "--no-commit-id", "--name-only", "-r", latest).stdout.strip())

            run(checkout, "git", "checkout", "--detach", tested)
            stale = run(checkout, "bash", "tools/publish_game_version.sh", tested)
            self.assertIn("Skipping version increment", stale.stdout)
            self.assertEqual(latest, run(remote, "git", "rev-parse", "main").stdout.strip())
            self.assertNotEqual(0, run(checkout, "bash", "tools/publish_game_version.sh", latest, check=False).returncode)
