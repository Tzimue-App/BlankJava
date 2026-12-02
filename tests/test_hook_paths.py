"""
Checks that the Claude hooks match file paths case-insensitively on Windows (issue #151).

`relative_target` (.claude/hooks/lib.sh) folds case when `cygpath` is available (Git Bash on
Windows); without it (Linux, macOS) the match stays case-sensitive. The Windows cases are skipped
where bash has no `cygpath`; the case-sensitive cases hide `cygpath` with a PATH of wrappers, so
they run everywhere. Needs bash and jq on PATH, as the hooks do. Run from the repository root:
    python -m pytest tests/
"""

import json
import os
import shutil
import subprocess
import tempfile
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
HOOKS = os.path.join(ROOT, ".claude", "hooks")
PROTECT = os.path.join(HOOKS, "protect-migrations.sh")
FORMAT = os.path.join(HOOKS, "format-frontend.sh")
GUARD = os.path.join(HOOKS, "audit-write-guard.sh")
BASH = shutil.which("bash")
MIGRATIONS = "backend/src/main/resources/db/migration"
MIGRATION = "V1__baseline.sql"
PRETTIER_BIN = os.path.join(ROOT, "frontend", "node_modules", ".bin")
# Commands the hooks run on the Write/Edit path, apart from cygpath and the bash builtins.
TOOLS = ("cat", "dirname", "jq", "realpath", "tr")


def bash_command(name):
    """The path bash finds for a command, or None."""
    if not BASH:
        return None
    proc = subprocess.run([BASH, "-c", f"command -v {name}"], capture_output=True, text=True)
    return proc.stdout.strip() or None


CYGPATH = bash_command("cygpath")
HAS_TOOLS = BASH is not None and bash_command("jq") is not None


def run_hook(hook, file_path, root=ROOT, path=None, tool="Edit"):
    """Runs a hook on an Edit or Write of file_path; returns (exit code, stdout, stderr)."""
    payload = json.dumps({"tool_name": tool, "tool_input": {"file_path": file_path}})
    env = dict(os.environ, CLAUDE_PROJECT_DIR=root)
    if path is not None:
        env["PATH"] = path
    proc = subprocess.run(
        [BASH, hook], input=payload, capture_output=True, text=True, encoding="utf-8", env=env, cwd=ROOT
    )
    return proc.returncode, proc.stdout, proc.stderr


def migration_path(root=ROOT, folder=MIGRATIONS, name=MIGRATION):
    return os.path.join(root, *folder.split("/"), name)


def swapped(text):
    """Text with the case of every letter swapped, so it differs from text whenever it has letters."""
    return text.swapcase()


@unittest.skipUnless(HAS_TOOLS, "the hooks need bash and jq")
@unittest.skipUnless(CYGPATH, "Windows only: bash has no cygpath (case-sensitive system)")
class WindowsCaseInsensitiveTest(unittest.TestCase):
    def test_existing_migration_is_blocked_in_any_case(self):
        drive, rest = os.path.splitdrive(ROOT)
        for path in (
            migration_path(),
            migration_path(root=ROOT.lower()),
            migration_path(folder="Backend/src/main/resources/db/migration"),
            migration_path(root=drive.lower() + rest.upper(), name=MIGRATION.lower()),
            migration_path().replace("\\", "/"),
        ):
            with self.subTest(path=path):
                code, _, err = run_hook(PROTECT, path)
                self.assertEqual(code, 2, f"{path}: {err}")
                self.assertIn("existing Flyway migration", err)

    def test_existing_migration_is_blocked_with_a_root_in_another_case(self):
        code, _, err = run_hook(PROTECT, migration_path(), root=swapped(ROOT))
        self.assertEqual(code, 2, err)

    def test_new_migration_is_allowed_in_any_case(self):
        for path in (
            migration_path(name="V999__x.sql"),
            migration_path(root=ROOT.lower(), name="v999__X.SQL"),
            migration_path(folder="Backend/SRC/main/resources/db/Migration", name="V999__x.sql"),
        ):
            with self.subTest(path=path):
                self.assertEqual(run_hook(PROTECT, path), (0, "", ""))

    def test_auditor_writes_inside_its_folder_with_a_root_in_another_case(self):
        for path in (
            os.path.join(ROOT.lower(), ".audits", "claude-env", "x.md"),
            os.path.join(ROOT.upper(), ".audits", "claude-env", "x.md"),
            os.path.join(ROOT, ".Audits", "Claude-Env", "x.md"),
        ):
            with self.subTest(path=path):
                code, out, err = run_hook(GUARD, path, tool="Write")
                self.assertEqual(code, 0, f"{path}: {err}")
                decision = json.loads(out)["hookSpecificOutput"]["permissionDecision"]
                self.assertEqual(decision, "allow")

    def test_auditor_writes_outside_its_folder_are_still_refused(self):
        for path in (
            os.path.join(ROOT.lower(), "src", "x.txt"),
            os.path.join(ROOT.upper(), ".audits", "x.md"),
            os.path.join(ROOT.upper(), ".audits", "claude-env", "..", "..", "x.md"),
            os.path.join(ROOT.lower() + "-other", ".audits", "claude-env", "x.md"),
        ):
            with self.subTest(path=path):
                code, _, err = run_hook(GUARD, path, tool="Write")
                self.assertEqual(code, 2, path)
                self.assertIn("audit guard:", err)

    @unittest.skipUnless(
        os.path.exists(os.path.join(PRETTIER_BIN, "prettier"))
        or os.path.exists(os.path.join(PRETTIER_BIN, "prettier.cmd")),
        "Prettier is not installed (npm ci in frontend/)",
    )
    def test_frontend_file_in_another_case_is_formatted(self):
        folder = os.path.join(ROOT, "frontend", "projects", "web", "src", "app")
        name = "zz-Hook-Case-Probe.ts"
        real = os.path.join(folder, name)
        with open(real, "w", encoding="utf-8", newline="\n") as f:
            f.write('const  probe  =  "x"\n')
        try:
            other = os.path.join(ROOT.lower(), "FRONTEND", "projects", "Web", "src", "app", name.upper())
            code, _, err = run_hook(FORMAT, other)
            self.assertEqual(code, 0, err)
            with open(real, encoding="utf-8") as f:
                self.assertEqual(f.read(), "const probe = 'x';\n")
            self.assertIn(name, os.listdir(folder), "the real file keeps its name")
        finally:
            os.remove(real)


@unittest.skipUnless(HAS_TOOLS, "the hooks need bash and jq")
class CaseSensitiveWithoutCygpathTest(unittest.TestCase):
    """Runs the hooks with a PATH that has the commands they need but no cygpath."""

    @classmethod
    def setUpClass(cls):
        cls.bin = tempfile.mkdtemp(prefix="hook-path-")
        for tool in TOOLS:
            target = bash_command(tool)
            wrapper = os.path.join(cls.bin, tool)
            with open(wrapper, "w", encoding="utf-8", newline="\n") as f:
                f.write(f"#!/bin/sh\nexec '{target}' \"$@\"\n")
            os.chmod(wrapper, 0o755)
        cls.path = cls.bin

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.bin, ignore_errors=True)

    def run_hook(self, hook, file_path, root=ROOT, tool="Edit"):
        return run_hook(hook, file_path, root=root, path=self.path, tool=tool)

    def test_cygpath_is_hidden(self):
        env = dict(os.environ, PATH=self.path)
        proc = subprocess.run(
            [BASH, "-c", "command -v cygpath; command -v jq"], capture_output=True, text=True, env=env
        )
        self.assertNotIn("cygpath", proc.stdout)
        self.assertIn("jq", proc.stdout)

    def test_existing_migration_with_the_exact_case_is_blocked(self):
        code, _, err = self.run_hook(PROTECT, migration_path())
        self.assertEqual(code, 2, err)

    def test_matching_stays_case_sensitive(self):
        self.assertEqual(
            self.run_hook(PROTECT, migration_path(folder="Backend/src/main/resources/db/migration")),
            (0, "", ""),
        )
        self.assertEqual(self.run_hook(PROTECT, migration_path(root=swapped(ROOT))), (0, "", ""))

    def test_auditor_write_with_a_root_in_another_case_is_refused(self):
        code, _, err = self.run_hook(GUARD, os.path.join(swapped(ROOT), ".audits", "claude-env", "x.md"), tool="Write")
        self.assertEqual(code, 2)
        self.assertIn("audit guard:", err)

    def test_auditor_write_inside_its_folder_is_allowed(self):
        code, out, err = self.run_hook(GUARD, os.path.join(ROOT, ".audits", "claude-env", "x.md"), tool="Write")
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out)["hookSpecificOutput"]["permissionDecision"], "allow")


@unittest.skipUnless(HAS_TOOLS, "the hooks need bash and jq")
class OutsideTheProjectTest(unittest.TestCase):
    """A path outside the project, in any case, is left alone (with or without cygpath)."""

    def test_migration_hook_ignores_paths_outside_the_project(self):
        with tempfile.TemporaryDirectory() as other:
            target = migration_path(root=other)
            os.makedirs(os.path.dirname(target))
            with open(target, "w", encoding="utf-8") as f:
                f.write("select 1;\n")
            for path in (target, target.lower(), target.upper(), migration_path(root=ROOT + "-other")):
                with self.subTest(path=path):
                    self.assertEqual(run_hook(PROTECT, path), (0, "", ""))

    def test_format_hook_ignores_paths_outside_the_project(self):
        content = 'const  probe  =  "x"\n'
        with tempfile.TemporaryDirectory() as other:
            target = os.path.join(other, "frontend", "probe.ts")
            os.makedirs(os.path.dirname(target))
            with open(target, "w", encoding="utf-8", newline="\n") as f:
                f.write(content)
            for path in (target, target.lower(), target.upper(), os.path.join(ROOT + "-other", "frontend", "probe.ts")):
                with self.subTest(path=path):
                    self.assertEqual(run_hook(FORMAT, path), (0, "", ""))
            with open(target, encoding="utf-8", newline="") as f:
                self.assertEqual(f.read(), content)


if __name__ == "__main__":
    unittest.main()
