import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from release_notes import prepare


WORKFLOW = Path(__file__).resolve().parents[1] / ".github" / "workflows" / "build.yml"
BASH = os.environ.get("TEST_BASH") or shutil.which("bash")


def workflow_script(name):
    content = WORKFLOW.read_text(encoding="utf-8")
    section = content.split(f"      - name: {name}\n", 1)[1]
    script = section.split("        run: |\n", 1)[1]
    lines = []
    for line in script.splitlines():
        if line.startswith("          "):
            lines.append(line[10:])
        elif not line.strip():
            lines.append("")
        else:
            break
    return "\n".join(lines).replace("${{ steps.release_info.outputs.NEXT_VER_CODE }}", "101")


@unittest.skipUnless(BASH and shutil.which("git"), "Bash and Git are required")
class ReleaseNotesWorkflowTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.remote = self.root / "origin.git"
        self.work = self.root / "work"
        self.runner = self.root / "runner"
        self.runner.mkdir()
        self.git("init", "--bare", str(self.remote), cwd=self.root)
        self.git("init", "-b", "main", str(self.work), cwd=self.root)
        self.git("config", "core.autocrlf", "false")
        self.git("remote", "add", "origin", str(self.remote))
        self.original = "## 2026-12-07\n- Migration to Morphe.\n"
        self.notes = self.work / "release-notes.md"
        self.notes.write_bytes(self.original.encode())
        self.git("add", "release-notes.md")
        self.commit("Initial notes")
        self.git("push", "-u", "origin", "main")
        self.git("switch", "--orphan", "update")
        (self.work / "build.md").write_bytes(b"Previous build\n")
        self.git("add", "build.md")
        self.commit("Initial update")
        self.git("push", "-u", "origin", "update")
        self.git("switch", "main")
        self.git("fetch", "origin")

        text, published = prepare(self.original, "101")
        (self.runner / "release-notes-original.md").write_bytes(self.original.encode())
        (self.runner / "release-notes-published.md").write_bytes(published.encode())
        (self.runner / "release-notes-new.md").write_bytes(text.encode())
        (self.runner / "release-notes.pending.json").write_bytes(
            (json.dumps({"version": "101", "original": self.original, "published": published}) + "\n").encode()
        )
        (self.runner / "release-history-base").write_bytes(
            (self.git("rev-parse", "origin/update") + "\n").encode()
        )

    def git(self, *args, cwd=None, check=True):
        result = subprocess.run(
            ["git", *args], cwd=cwd or self.work, capture_output=True, text=True, check=check
        )
        return result.stdout.strip()

    def commit(self, message, cwd=None):
        self.git(
            "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
            "commit", "-m", message, cwd=cwd
        )

    def run_step(self, name):
        return subprocess.run(
            [BASH, "-e", "-o", "pipefail", "-c", workflow_script(name)],
            cwd=self.work,
            env={
                **os.environ,
                "RUNNER_TEMP": str(self.runner),
                "GITHUB_OUTPUT": str(self.runner / "github-output"),
            },
            capture_output=True,
            text=True,
        )

    def start_guard(self):
        result = self.run_step("Guard release notes before publication")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def publish_update(self):
        (self.runner / "module-changelog.md").write_bytes(b"Build 101\n")
        (self.runner / "release-history-next.json").write_bytes(b"[]\n")
        (self.work / "build").mkdir(exist_ok=True)
        result = self.run_step("Update changelog and update json")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.git("add", "build.md", "release-history.json", "dummy-update.json")
        self.commit("Publish changelog")
        self.git("push", "origin", "HEAD:refs/heads/update")

    def remote_guard_exists(self):
        self.git("fetch", "origin")
        return subprocess.run(
            ["git", "cat-file", "-e", "origin/update:release-notes.pending.json"],
            cwd=self.work, capture_output=True
        ).returncode == 0

    def test_success_updates_main_and_clears_guard(self):
        self.start_guard()
        self.assertTrue(self.remote_guard_exists())
        self.publish_update()
        result = self.run_step("Finalize release notes")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.remote_guard_exists())
        notes = self.git("show", "origin/main:release-notes.md")
        self.assertIn("## Build No. 101 (2026-12-07)", notes)
        self.assertIn("- Migration to Morphe.", notes)

    def test_interrupted_publication_keeps_guard_and_blocks_retry(self):
        self.start_guard()
        result = self.run_step("Check release notes guard")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unresolved release notes", result.stdout)
        self.assertTrue(self.remote_guard_exists())
        self.assertEqual(self.git("show", "origin/main:release-notes.md"), self.original.strip())

    def test_concurrent_note_edit_keeps_guard_and_blocks_next_build(self):
        self.start_guard()
        other = self.root / "other"
        self.git("clone", "-b", "main", str(self.remote), str(other), cwd=self.root)
        (other / "release-notes.md").write_bytes((self.original + "\nNew edit\n").encode())
        self.git("add", "release-notes.md", cwd=other)
        self.commit("Concurrent edit", cwd=other)
        self.git("push", "origin", "HEAD:refs/heads/main", cwd=other)
        self.publish_update()

        result = self.run_step("Finalize release notes")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("changed on main after the release", result.stdout)
        self.assertTrue(self.remote_guard_exists())
        self.assertIn("New edit", self.git("show", "origin/main:release-notes.md"))
        result = self.run_step("Check release notes guard")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unresolved release notes", result.stdout)

    def test_edit_before_publication_does_not_create_guard(self):
        other = self.root / "other"
        self.git("clone", "-b", "main", str(self.remote), str(other), cwd=self.root)
        (other / "release-notes.md").write_bytes((self.original + "\nNew edit\n").encode())
        self.git("add", "release-notes.md", cwd=other)
        self.commit("Concurrent edit", cwd=other)
        self.git("push", "origin", "HEAD:refs/heads/main", cwd=other)

        result = self.run_step("Guard release notes before publication")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("changed on main during the build", result.stdout)
        self.assertFalse(self.remote_guard_exists())


if __name__ == "__main__":
    unittest.main()
