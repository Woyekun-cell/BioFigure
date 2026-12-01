import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import skill_update as updates


class SkillUpdateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.directory = Path(self.tmp.name)
        self.profile = self.directory / "private" / "preferences.sqlite"
        env = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.profile), BIOFIGURE_UPDATE_CHECK="on")
        env.start()
        self.addCleanup(env.stop)
        version = patch.object(updates, "installed_version", return_value="3.8.9")
        version.start()
        self.addCleanup(version.stop)
        self.release = {"tag_name": "v3.10.0", "body": "## 更新\n可以按数据选择图库参考。\n补齐图层。",
                        "draft": False, "prerelease": False}

    def endpoint(self, release):
        return patch.object(updates, "urlopen", side_effect=lambda *args, **kwargs:
                            io.BytesIO(json.dumps(release).encode()))

    def cli(self, *args):
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            rc = updates.main(args)
        self.assertEqual(rc, 0)
        return stdout.getvalue()

    def test_notice_once_even_in_noninteractive_host_and_no_network_for_fresh_cache(self):
        with self.endpoint(self.release) as called:
            first = self.cli("--notice")
            self.assertIn("v3.10.0", first)
            self.assertIn("可以按数据选择图库参考", first)
            self.assertEqual(self.cli("--notice"), "")
            with patch.object(updates, "installed_version", return_value="3.8.10"):
                self.assertEqual(self.cli("--notice"), "")
            self.assertEqual(called.call_count, 1)
            self.assertEqual(called.call_args.args[0].full_url, updates.API)
        with patch.object(updates, "urlopen", side_effect=AssertionError("unexpected network")):
            cached = json.loads(self.cli("--cached", "--json"))
            self.assertEqual(cached["status"], "update_available")
            self.assertEqual(updates.gallery_status(self.profile)["url"], updates.RELEASES + "/tag/v3.10.0")
        self.assertFalse(self.profile.exists())
        with self.endpoint(dict(self.release, tag_name="v3.10.1")):
            updates.check_release()
            self.assertIn("v3.10.1", self.cli("--notice"))

    def test_network_failure_keeps_previous_release_and_backs_off(self):
        with self.endpoint(self.release):
            updates.check_release()
        with patch.object(updates, "urlopen", side_effect=TimeoutError()) as failed:
            result = updates.check_release()
            self.assertTrue(result["stale"])
            self.assertEqual(result["latest"], "v3.10.0")
            self.assertIn("v3.10.0", self.cli("--notice"))
            self.assertEqual(failed.call_count, 1)

    def test_disabled_notifications_and_offline_metadata_are_read_only(self):
        with patch.dict(os.environ, BIOFIGURE_UPDATE_CHECK="off"), patch.object(
                updates, "urlopen", side_effect=AssertionError("unexpected network")):
            self.assertEqual(updates.gallery_status()["status"], "disabled")
            self.assertEqual(updates.gallery_status(offline=True)["status"], "disabled")
            self.assertEqual(self.cli("--notice"), "")
            self.assertEqual(json.loads(self.cli("--cached", "--json"))["status"], "unchecked")
        self.assertFalse(self.profile.parent.exists())

    def test_turning_off_checks_suppresses_cached_web_reminder(self):
        with self.endpoint(self.release):
            self.assertEqual(updates.check_release()["status"], "update_available")
        with patch.dict(os.environ, BIOFIGURE_UPDATE_CHECK="off"), patch.object(
                updates, "urlopen", side_effect=AssertionError("unexpected network")):
            self.assertEqual(updates.gallery_status()["status"], "disabled")
            self.assertEqual(updates.cached_status()["status"], "update_available")

    def test_draft_prerelease_bad_tag_and_invalid_json_never_yield_upgrade(self):
        values = [dict(self.release, prerelease=True), dict(self.release, draft=True),
                  dict(self.release, tag_name="https://example.test/run"), ["not a release"]]
        for value in values:
            with self.subTest(value=value), self.endpoint(value):
                self.assertEqual(updates.check_release()["status"], "offline")
        with self.endpoint(dict(self.release, tag_name="v3.8.9")):
            self.assertEqual(updates.check_release()["status"], "current")
        with self.endpoint(dict(self.release, tag_name="v3.8.0")):
            self.assertEqual(updates.check_release()["status"], "ahead")

    def test_expired_background_lease_recovers_and_stale_worker_cannot_overwrite(self):
        path = updates._path(None)
        with patch.object(updates.time, "time", return_value=100):
            first = updates._reserve(path)
            self.assertTrue(first)
            self.assertIsNone(updates._reserve(path, force=True))
        with patch.object(updates.time, "time", return_value=100 + updates.LEASE + 1):
            second = updates._reserve(path)
            with self.endpoint(self.release):
                updates._refresh(path, second)
            with self.endpoint(dict(self.release, tag_name="v3.8.0")):
                updates._refresh(path, first)
            self.assertEqual(updates.cached_status()["latest"], "v3.10.0")

    def test_cli_entry_outside_project_preserves_stdout_and_profile(self):
        env = dict(os.environ, BIOFIGURE_UPDATE_CHECK="off")
        cli = [sys.executable, str(ROOT / "bin/biofigure")]
        for arguments, expect in [(["update", "--cached", "--json"], "unchecked"),
                                  (["gallery", "list"], []), (["update", "--notice"], "")]:
            result = subprocess.run([*cli, *arguments], cwd=self.directory, env=env,
                                    capture_output=True, text=True, check=True)
            if expect == "unchecked":
                self.assertEqual(json.loads(result.stdout)["status"], expect)
            elif expect == "":
                self.assertEqual(result.stdout, "")
            else:
                self.assertEqual(json.loads(result.stdout), expect)
            self.assertEqual(result.stderr, "")
        self.assertFalse(self.profile.parent.exists())

    def test_install_guidance_for_clean_dirty_sparse_and_standalone(self):
        root = self.directory / "repo" / "biofigure"
        root.mkdir(parents=True)
        self.assertIn("临时目录", updates.install_guidance("v3.10.0", root))
        def git(*args):
            subprocess.run(["git", "-C", str(root.parent), *args], capture_output=True, check=True)
        git("init", "-b", "main")
        git("remote", "add", "origin", "https://github.com/Woyekun-cell/BioFigure.git")
        (root / "SKILL.md").write_text("fixture")
        git("add", ".")
        git("-c", "user.name=BioFigure", "-c", "user.email=fixture@example.test", "commit", "-m", "fixture")
        self.assertIn("git merge --ff-only v3.10.0", updates.install_guidance("v3.10.0", root))
        git("sparse-checkout", "set", "biofigure")
        self.assertIn("git merge --ff-only", updates.install_guidance("v3.10.0", root))
        (root / "mine.txt").write_text("user file")
        self.assertIn("本地改动", updates.install_guidance("v3.10.0", root))
        self.assertEqual((root / "mine.txt").read_text(), "user file")
        git("switch", "-c", "my-work")
        self.assertNotIn("git merge --ff-only", updates.install_guidance("v3.10.0", root))


if __name__ == "__main__":
    unittest.main()
