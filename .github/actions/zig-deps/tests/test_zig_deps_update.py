import importlib.util
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("updater", Path(__file__).resolve().parents[1] / "zig-deps-update.py")
updater = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(updater)

TAGS = "\n".join(
    f"abc123\trefs/tags/{tag}"
    for tag in (
        "libsmb2-5.0.0",
        "libsmb2-6.2",
        "libsmb2-6.2.0",
        "libsmb2-6.10.0",
        "libsmb2-7.0.0",
        "libsmb2-7.0.1-rc1",
        "libsmb2-8.0.0-rc1",
        "v9.0.0",
    )
)


class DependencyUpdates(unittest.TestCase):
    def test_version_parses_after_last_dash(self):
        self.assertEqual(updater.version("libsmb2-7.0.0"), (7, 0, 0))
        self.assertEqual(updater.version("v1.2.30"), (1, 2, 30))
        self.assertEqual(updater.version("1.2.3"), (1, 2, 3))
        with self.assertRaises(ValueError):
            updater.version("libsmb2-7.0.0-rc1")

    def test_git_tag_prefix(self):
        old = "git+https://github.com/sahlberg/libsmb2#libsmb2-6.10.0"
        completed = subprocess.CompletedProcess(["git"], 0, TAGS, "")
        with patch.object(updater.subprocess, "run", return_value=completed) as run:
            self.assertEqual(
                updater.candidate(old),
                ((6, 10, 0), (7, 0, 0), "git+https://github.com/sahlberg/libsmb2#libsmb2-7.0.0"),
            )
            args = run.call_args.args[0]
            self.assertEqual(args, ["git", "ls-remote", "--tags", "--refs", "https://github.com/sahlberg/libsmb2"])
        with patch.object(updater.subprocess, "run", return_value=completed):
            self.assertEqual(
                updater.candidate("git+https://github.com/sahlberg/libsmb2#libsmb2-7.0.0"),
                ((7, 0, 0), (7, 0, 0), "git+https://github.com/sahlberg/libsmb2#libsmb2-7.0.0"),
            )
        with patch.object(updater.subprocess, "run", return_value=completed):
            self.assertEqual(
                updater.candidate("git+https://github.com/sahlberg/libsmb2#libsmb2-8.0.0"),
                ((8, 0, 0), (7, 0, 0), "git+https://github.com/sahlberg/libsmb2#libsmb2-8.0.0"),
            )

    def test_unsupported_url_returns_none(self):
        for url in (
            "https://github.com/sahlberg/libsmb2/archive/refs/tags/libsmb2-7.0.0.tar.gz",
            "https://example.com/foo.tar.gz",
        ):
            with patch.object(updater.subprocess, "run") as run:
                self.assertIsNone(updater.candidate(url))
                run.assert_not_called()

    def test_package_hash_clean_env_and_format(self):
        url = "git+https://github.com/sahlberg/libsmb2#libsmb2-7.1.0"
        value = "N-V-" + "a" * 44
        completed = subprocess.CompletedProcess(["zig"], 0, value + "\n", "")
        with tempfile.TemporaryDirectory() as work, patch.dict(
            os.environ, {"GH_TOKEN": "gh", "GITHUB_TOKEN": "g", "PATH": "/bin", "HOME": "/home/x", "ZIG_GLOBAL_CACHE_DIR": "/bad"}
        ), patch.object(updater.subprocess, "run", return_value=completed) as run:
            self.assertEqual(updater.package_hash(url, Path(work)), value)
            args, kwargs = run.call_args
            self.assertEqual(args[0], ["zig", "fetch", url])
            self.assertEqual(kwargs["cwd"], Path(work))
            env = kwargs["env"]
            self.assertNotIn("GH_TOKEN", env)
            self.assertNotIn("GITHUB_TOKEN", env)
            self.assertEqual(env["ZIG_GLOBAL_CACHE_DIR"], str(Path(work) / "cache"))
            self.assertEqual(env["PATH"], "/bin")
        bad = subprocess.CompletedProcess(["zig"], 0, "short\n", "")
        with tempfile.TemporaryDirectory() as work, patch.object(updater.subprocess, "run", return_value=bad):
            with self.assertRaises(ValueError):
                updater.package_hash(url, Path(work))


if __name__ == "__main__":
    unittest.main()
