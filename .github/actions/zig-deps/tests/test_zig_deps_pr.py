import os
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

MODULE = runpy.run_path(str(Path(__file__).resolve().parents[1] / "zig-deps-pr.py"))
GLOBALS = MODULE["publish"].__globals__

MANIFEST = '''.{
    .dependencies = .{
        .libsmb2 = .{
            .url = "git+https://github.com/sahlberg/libsmb2#libsmb2-7.0.0",
            .hash = "N-V-old",
        },
    },
}
'''
MANIFEST = MANIFEST.replace("N-V-old", "N-V-" + "a" * 44)
CANDIDATE = MANIFEST.replace("libsmb2-7.0.0", "libsmb2-7.1.0").replace("N-V-" + "a" * 44, "N-V-" + "b" * 44)


class PatchTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.previous = Path.cwd()
        os.chdir(self.temp.name)
        subprocess.run(["git", "init", "-q"], check=True)
        Path("build.zig.zon").write_text(MANIFEST)
        Path("other").write_text("original\n")
        subprocess.run(["git", "add", "."], check=True)
        subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "base"], check=True)

    def tearDown(self):
        os.chdir(self.previous)
        self.temp.cleanup()

    def patch_for(self, path, text):
        p = Path(path)
        original = p.read_text()
        p.write_text(text)
        diff = subprocess.check_output(["git", "diff"])
        p.write_text(original)
        patchfile = Path("test.patch").resolve()
        patchfile.write_bytes(diff)
        return patchfile

    def test_patch_scope(self):
        files, summary = MODULE["prepare"](self.patch_for("build.zig.zon", CANDIDATE))
        self.assertEqual(files["build.zig.zon"], CANDIDATE)
        self.assertIn("libsmb2", summary)

    def test_reject_unrelated_file(self):
        with self.assertRaises(ValueError):
            MODULE["prepare"](self.patch_for("other", "malicious\n"))

    def test_reject_source_swap_and_downgrade(self):
        before = {"build.zig.zon": MANIFEST}
        downgrade = CANDIDATE.replace("libsmb2-7.1.0", "libsmb2-6.9.0")
        swap = CANDIDATE.replace("sahlberg/libsmb2", "attacker/libsmb2")
        prefix = CANDIDATE.replace("libsmb2-7.1.0", "v7.1.0")
        same_hash = CANDIDATE.replace("N-V-" + "b" * 44, "N-V-" + "a" * 44)
        for candidate in (downgrade, swap, prefix, same_hash):
            with self.subTest(candidate=candidate):
                with self.assertRaises(ValueError):
                    MODULE["validate_changes"](before, {"build.zig.zon": candidate})
        with self.assertRaises(ValueError):
            MODULE["validate_changes"](before, {"build.zig.zon": CANDIDATE, "build.zig": "run arbitrary code\n"})

    def test_reject_wrong_source_format(self):
        old = "git+https://github.com/sahlberg/libsmb2.git#libsmb2-7.0.0"
        manifest = MANIFEST.replace("sahlberg/libsmb2#libsmb2-7.0.0", "sahlberg/libsmb2.git#libsmb2-7.0.0")
        before = {"build.zig.zon": manifest}
        accepted = manifest.replace("libsmb2-7.0.0", "libsmb2-7.1.0").replace("a" * 44, "b" * 44)
        MODULE["validate_changes"](before, {"build.zig.zon": accepted})
        dropped_suffix = accepted.replace(".git#", "#")
        with self.assertRaisesRegex(ValueError, "unexpected archive or source format"):
            MODULE["validate_changes"](before, {"build.zig.zon": dropped_suffix})
        archive = "https://github.com/sahlberg/libsmb2/archive/refs/tags/libsmb2-7.0.0.tar.gz"
        before_archive = {"build.zig.zon": MANIFEST.replace("git+https://github.com/sahlberg/libsmb2#libsmb2-7.0.0", archive)}
        with self.assertRaisesRegex(ValueError, "unsupported update source"):
            MODULE["validate_changes"](before_archive, {"build.zig.zon": accepted})

    def test_reject_manifest_code(self):
        candidate = CANDIDATE.replace(".dependencies =", '.version = "broken",\n    .dependencies =')
        with self.assertRaises(ValueError):
            MODULE["prepare"](self.patch_for("build.zig.zon", candidate))


class PublishTests(unittest.TestCase):
    def test_base_env_default_and_override(self):
        self.assertEqual(MODULE["BASE"], "next")
        with patch.dict(os.environ, {"ZIG_DEPS_BASE": "master"}):
            overridden = runpy.run_path(str(Path(__file__).resolve().parents[1] / "zig-deps-pr.py"))
        self.assertEqual(overridden["BASE"], "master")

    def test_new_pr_and_repeat(self):
        files = {"build.zig.zon": CANDIDATE}
        repo, base, branch = "vmvarela/smbwebclient", "base", "zig-deps/update"
        state = {"branch": None, "pulls": [], "contents": {"build.zig.zon": MANIFEST}, "fail_body": False}
        body_updates = []
        def ref(_, name):
            return base if name == "next" else state["branch"]
        def api(endpoint, method="GET", data=None, missing=False):
            if "/pulls?" in endpoint:
                return state["pulls"]
            if endpoint.endswith("/git/refs"):
                self.assertEqual(data, {"ref": "refs/heads/" + branch, "sha": base})
                state["branch"] = base
                return {}
            if "/compare/" in endpoint:
                return {"status": "ahead", "ahead_by": 1, "commits": [{"author": {"login": "github-actions[bot]"}, "commit": {"verification": {"verified": True}}}], "files": [{"filename": "build.zig.zon"}], "merge_base_commit": {"sha": base}}
            if endpoint.endswith("/pulls") and method == "POST":
                state["pulls"].append({"number": 123, "state": "open", "user": {"login": "github-actions[bot]"}, "head": {"sha": state["branch"]}, "html_url": "https://example.test/pr", "body": data["body"] + "\nHuman note"})
                return state["pulls"][0]
            if endpoint.endswith("/pulls/123"):
                if method == "GET":
                    return state["pulls"][0]
                if method == "PATCH":
                    if state["fail_body"]:
                        raise RuntimeError("simulated PR body outage")
                    state["pulls"][0]["body"] = data["body"]
                    body_updates.append(data["body"])
                    return state["pulls"][0]
            self.fail(f"unexpected API call: {method} {endpoint}")
        commits = []
        def signed(_, head, changes):
            self.assertEqual(head, state["branch"])
            self.assertEqual(set(changes), {"build.zig.zon"})
            commits.append(changes)
            state["branch"] = f"signed-{len(commits)}"
            state["contents"].update(changes)
            if state["pulls"]:
                state["pulls"][0]["head"]["sha"] = state["branch"]
            return state["branch"]
        with patch.dict(GLOBALS, {"ref": ref, "api": api, "signed_commit": signed,
                                 "current_file": lambda _, __, path: state["contents"][path],
                                 "git": lambda *args: ""}), patch.dict(os.environ, {"GITHUB_RUN_ID": "123"}):
            MODULE["publish"](repo, base, files, "libsmb2 update")
            with patch.dict(os.environ, {"GITHUB_RUN_ID": "124"}):
                MODULE["publish"](repo, base, files, "libsmb2 update")
            self.assertEqual(body_updates, [])
            newer = CANDIDATE.replace("libsmb2-7.1.0", "libsmb2-7.2.0").replace("b" * 44, "c" * 44)
            newer_files = {**files, "build.zig.zon": newer}
            state["fail_body"] = True
            with self.assertRaisesRegex(RuntimeError, "simulated PR body outage"):
                MODULE["publish"](repo, base, newer_files, "next libsmb2 update")
            self.assertNotIn("next libsmb2 update", state["pulls"][0]["body"])
            state["fail_body"] = False
            state["pulls"][0]["body"] += "\nNew human note"
            MODULE["publish"](repo, base, newer_files, "next libsmb2 update")
        self.assertEqual(len(state["pulls"]), 1)
        self.assertEqual(len(commits), 2)
        self.assertEqual(len(body_updates), 1)
        self.assertIn("next libsmb2 update", state["pulls"][0]["body"])
        self.assertIn("Commit: `signed-2`", state["pulls"][0]["body"])
        self.assertIn("Human note", state["pulls"][0]["body"])
        self.assertIn("New human note", state["pulls"][0]["body"])

    def test_recover_orphan_branch_after_base_advances(self):
        files = {"build.zig.zon": CANDIDATE}
        head = "old-base"
        base = "new-base"
        writes = []
        def ref(_, branch):
            return base if branch == "next" else head
        def api(endpoint, method="GET", data=None, missing=False):
            nonlocal head
            if "/pulls?" in endpoint:
                return []
            if "/compare/" in endpoint:
                return {"status": "behind", "ahead_by": 0}
            if method == "PATCH" and endpoint.endswith("/git/refs/heads/zig-deps/update"):
                self.assertEqual(data, {"sha": base, "force": False})
                head = base
                writes.append("fast-forward")
                return {}
            if method == "POST" and endpoint.endswith("/pulls"):
                writes.append("new PR")
                return {"html_url": "https://example.test/pr"}
            self.fail(f"unexpected API call: {method} {endpoint}")
        def signed(_, expected, changes):
            nonlocal head
            self.assertEqual(expected, base)
            self.assertEqual(head, base)
            self.assertEqual(changes, {"build.zig.zon": CANDIDATE})
            head = "signed"
            writes.append("signed commit")
            return head
        with patch.dict(GLOBALS, {"ref": ref, "api": api, "signed_commit": signed,
                                 "current_file": lambda _, __, path: MANIFEST if path == "build.zig.zon" else ""}), patch.dict(os.environ, {"GITHUB_RUN_ID": "123"}):
            MODULE["publish"]("vmvarela/smbwebclient", base, files, "libsmb2 update")
        self.assertEqual(writes, ["fast-forward", "signed commit", "new PR"])

    def test_signed_commit_uses_expected_head_and_authored_files(self):
        calls = []
        def api(endpoint, method, data):
            calls.append((endpoint, method, data))
            return {"data": {"createCommitOnBranch": {"commit": {"oid": "new", "signature": {"isValid": True}}}}}
        with patch.dict(GLOBALS, {"api": api}):
            self.assertEqual(MODULE["signed_commit"]("vmvarela/smbwebclient", "expected", {"build.zig.zon": CANDIDATE}), "new")
        _, _, request = calls[0]
        self.assertEqual(request["variables"]["input"]["expectedHeadOid"], "expected")
        self.assertEqual(request["variables"]["input"]["branch"]["branchName"], "zig-deps/update")
        self.assertEqual(request["variables"]["input"]["fileChanges"]["additions"][0]["path"], "build.zig.zon")

    def test_reject_unverified_or_nonbot_commit(self):
        comparison = {"ahead_by": 1, "commits": [{"author": {"login": "human"}, "commit": {"verification": {"verified": True}}}], "files": [{"filename": "build.zig.zon"}]}
        with self.assertRaises(ValueError):
            MODULE["owned_branch"](comparison, "base")
        comparison["commits"][0]["author"]["login"] = "github-actions[bot]"
        comparison["commits"][0]["commit"]["verification"]["verified"] = False
        with self.assertRaises(ValueError):
            MODULE["owned_branch"](comparison, "base")

    def test_stale_base_and_human_pr(self):
        files = {"build.zig.zon": CANDIDATE}
        with patch.dict(GLOBALS, {"ref": lambda *_: "new", "api": lambda *_: self.fail("unexpected write")}):
            with self.assertRaises(ValueError):
                MODULE["publish"]("vmvarela/smbwebclient", "old", files, "update")
        with patch.dict(GLOBALS, {"ref": lambda *_: "base", "api": lambda *_: [{"state": "open", "user": {"login": "human"}}]}):
            with self.assertRaises(ValueError):
                MODULE["publish"]("vmvarela/smbwebclient", "base", files, "update")


if __name__ == "__main__":
    unittest.main()
