"""
Checks that the Claude hooks match file paths case-insensitively on Windows (issue #151).

`relative_target` (.claude/hooks/lib.sh) folds case when `cygpath` is available (Git Bash on
Windows); without it (Linux, macOS) the match stays case-sensitive. The Windows cases are skipped
where bash has no `cygpath`; the case-sensitive cases hide `cygpath` with a PATH of wrappers, so
they run everywhere. Needs bash and jq on PATH, as the hooks do. Run from the repository root:
    python -m pytest tests/
"""

import functools
import json
import os
import shutil
import subprocess
import tempfile
import unittest

from tests.test_audit_write_guard import BASH, GUARD, HOOKS, ROOT

LIB = os.path.join(HOOKS, "lib.sh")
PROTECT = os.path.join(HOOKS, "protect-migrations.sh")
FORMAT = os.path.join(HOOKS, "format-frontend.sh")
MIGRATIONS = "backend/src/main/resources/db/migration"
MIGRATION = "V1__baseline.sql"
PRETTIER_BIN = os.path.join(ROOT, "frontend", "node_modules", ".bin")
# Commands the hooks run on the Write/Edit path, apart from cygpath and the bash builtins.
TOOLS = ("cat", "dirname", "jq", "realpath", "tr")


@functools.lru_cache(maxsize=None)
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


def relative_target(file_path, root=ROOT, path=None):
    """What relative_target (lib.sh) returns for file_path."""
    env = dict(os.environ, CLAUDE_PROJECT_DIR=root)
    if path is not None:
        env["PATH"] = path
    proc = subprocess.run(
        [BASH, "-c", '. "$1" && relative_target "$2"', "bash", LIB.replace("\\", "/"), file_path],
        capture_output=True, text=True, encoding="utf-8", env=env, cwd=ROOT,
    )
    return proc.stdout


def migration_path(root=ROOT, folder=MIGRATIONS, name=MIGRATION):
    return os.path.join(root, *folder.split("/"), name)


class HookTest(unittest.TestCase):
    path = None  # PATH given to the hooks; None keeps the current one

    def run_hook(self, hook, file_path, root=ROOT, tool="Edit"):
        return run_hook(hook, file_path, root=root, path=self.path, tool=tool)

    def relative_target(self, file_path, root=ROOT):
        return relative_target(file_path, root=root, path=self.path)

    def assert_guard_allows(self, file_path, root=ROOT):
        code, out, err = self.run_hook(GUARD, file_path, root=root, tool="Write")
        self.assertEqual(code, 0, f"{file_path}: {err}")
        self.assertEqual(json.loads(out)["hookSpecificOutput"]["permissionDecision"], "allow", file_path)

    def assert_guard_refuses(self, file_path, root=ROOT):
        code, _, err = self.run_hook(GUARD, file_path, root=root, tool="Write")
        self.assertEqual(code, 2, file_path)
        self.assertIn("audit guard:", err)


@unittest.skipUnless(HAS_TOOLS, "the hooks need bash and jq")
@unittest.skipUnless(CYGPATH, "Windows only: bash has no cygpath (case-sensitive system)")
class WindowsCaseInsensitiveTest(HookTest):
    def test_existing_migration_is_blocked_in_any_case(self):
        drive, rest = os.path.splitdrive(ROOT)
        for path, root in (
            (migration_path(), ROOT),
            (migration_path(root=ROOT.lower()), ROOT),
            (migration_path(folder="Backend/src/main/resources/db/migration"), ROOT),
            (migration_path(root=drive.lower() + rest.upper(), name=MIGRATION.lower()), ROOT),
            (migration_path().replace("\\", "/"), ROOT),
            (migration_path(), ROOT.swapcase()),
        ):
            with self.subTest(path=path, root=root):
                code, _, err = self.run_hook(PROTECT, path, root=root)
                self.assertEqual(code, 2, f"{path}: {err}")
                self.assertIn("existing Flyway migration", err)

    def test_block_message_keeps_the_name_as_given(self):
        code, _, err = self.run_hook(PROTECT, migration_path(root=ROOT.lower()))
        self.assertEqual(code, 2, err)
        self.assertIn(f"{MIGRATION} is an existing Flyway migration", err)

    def test_relative_path_keeps_its_original_case(self):
        for path, root, expected in (
            (os.path.join(ROOT.lower(), "Backend", "Src", "V1__X.sql"), ROOT, "Backend/Src/V1__X.sql"),
            (os.path.join(ROOT, "Backend", "Src", "V1__X.sql"), ROOT.swapcase(), "Backend/Src/V1__X.sql"),
            (os.path.join(ROOT.upper(), ".Audits", "Claude-Env", "x.MD"), ROOT, ".Audits/Claude-Env/x.MD"),
        ):
            with self.subTest(path=path, root=root):
                self.assertEqual(self.relative_target(path, root=root), expected)

    def test_existing_migration_in_a_case_sensitive_folder_is_blocked(self):
        """A folder with NTFS case sensitivity on: the hook must look for the file in its exact case."""
        root = tempfile.mkdtemp(prefix="hook-case-sensitive-")
        try:
            proc = subprocess.run(
                ["fsutil", "file", "setCaseSensitiveInfo", root, "enable"], capture_output=True, text=True
            )
            if proc.returncode != 0:
                self.skipTest(f"cannot enable case sensitivity (admin or WSL needed): {proc.stdout.strip()}")
            target = migration_path(root=root)
            os.makedirs(os.path.dirname(target))
            with open(target, "w", encoding="utf-8") as f:
                f.write("-- applied\n")
            if os.path.exists(migration_path(root=root, name=MIGRATION.lower())):
                self.skipTest("the folder did not become case-sensitive")
            code, _, err = self.run_hook(PROTECT, target, root=root)
            self.assertEqual(code, 2, err)
            self.assertIn(f"{MIGRATION} is an existing Flyway migration", err)
        finally:
            shutil.rmtree(root, ignore_errors=True)

    def test_new_migration_is_allowed_in_any_case(self):
        for path in (
            migration_path(name="V999__x.sql"),
            migration_path(root=ROOT.lower(), name="v999__X.SQL"),
            migration_path(folder="Backend/SRC/main/resources/db/Migration", name="V999__x.sql"),
        ):
            with self.subTest(path=path):
                self.assertEqual(self.run_hook(PROTECT, path), (0, "", ""))

    def test_auditor_writes_inside_its_folder_with_a_root_in_another_case(self):
        for path in (
            os.path.join(ROOT.lower(), ".audits", "claude-env", "x.md"),
            os.path.join(ROOT.upper(), ".audits", "claude-env", "x.md"),
        ):
            with self.subTest(path=path):
                self.assert_guard_allows(path)

    def test_auditor_writes_outside_its_folder_are_still_refused(self):
        for path in (
            os.path.join(ROOT.lower(), "src", "x.txt"),
            os.path.join(ROOT.upper(), ".audits", "x.md"),
            os.path.join(ROOT, ".Audits", "Claude-Env", "x.md"),
            os.path.join(ROOT.upper(), ".audits", "claude-env", "..", "..", "x.md"),
            os.path.join(ROOT.lower() + "-other", ".audits", "claude-env", "x.md"),
        ):
            with self.subTest(path=path):
                self.assert_guard_refuses(path)

    @unittest.skipUnless(
        os.path.exists(os.path.join(PRETTIER_BIN, "prettier"))
        or os.path.exists(os.path.join(PRETTIER_BIN, "prettier.cmd")),
        "Prettier is not installed (npm ci in frontend/)",
    )
    def test_frontend_file_in_another_case_is_formatted(self):
        folder = os.path.join(ROOT, "frontend", "projects", "web", "src", "app")
        name = "zz-Hook-Case-Probe.ts"
        real = os.path.join(folder, name)
        if os.path.exists(real):  # left by an interrupted run
            os.remove(real)
        with open(real, "w", encoding="utf-8", newline="\n") as f:
            f.write('const  probe  =  "x"\n')
        try:
            other = os.path.join(ROOT.lower(), "FRONTEND", "projects", "Web", "src", "app", name.upper())
            code, _, err = self.run_hook(FORMAT, other)
            self.assertEqual(code, 0, err)
            with open(real, encoding="utf-8") as f:
                self.assertEqual(f.read(), "const probe = 'x';\n")
            self.assertIn(name, os.listdir(folder), "the real file keeps its name")
        finally:
            os.remove(real)


@unittest.skipUnless(HAS_TOOLS, "the hooks need bash and jq")
class CaseSensitiveWithoutCygpathTest(HookTest):
    """Runs the hooks with a PATH that has the commands they need but no cygpath."""

    @classmethod
    def setUpClass(cls):
        missing = [tool for tool in TOOLS if bash_command(tool) is None]
        if missing:
            raise unittest.SkipTest(f"bash does not find {', '.join(missing)}")
        cls.path = tempfile.mkdtemp(prefix="hook-path-")
        for tool in TOOLS:
            wrapper = os.path.join(cls.path, tool)
            with open(wrapper, "w", encoding="utf-8", newline="\n") as f:
                f.write(f"#!/bin/sh\nexec '{bash_command(tool)}' \"$@\"\n")
            os.chmod(wrapper, 0o755)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.path, ignore_errors=True)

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
        self.assertIn(f"{MIGRATION} is an existing Flyway migration", err)

    def test_relative_path_is_kept_as_is(self):
        path = os.path.join(ROOT, "Backend", "Src", "V1__X.sql")
        self.assertEqual(self.relative_target(path), "Backend/Src/V1__X.sql")

    def test_matching_stays_case_sensitive(self):
        self.assertEqual(
            self.run_hook(PROTECT, migration_path(folder="Backend/src/main/resources/db/migration")),
            (0, "", ""),
        )
        self.assertEqual(self.run_hook(PROTECT, migration_path(root=ROOT.swapcase())), (0, "", ""))

    def test_auditor_write_with_a_root_in_another_case_is_refused(self):
        self.assert_guard_refuses(os.path.join(ROOT.swapcase(), ".audits", "claude-env", "x.md"))

    def test_auditor_write_inside_its_folder_is_allowed(self):
        self.assert_guard_allows(os.path.join(ROOT, ".audits", "claude-env", "x.md"))


@unittest.skipUnless(HAS_TOOLS, "the hooks need bash and jq")
class OutsideTheProjectTest(HookTest):
    """A path outside the project, in any case, is left alone (with or without cygpath)."""

    def test_hooks_ignore_paths_outside_the_project(self):
        content = 'const  probe  =  "x"\n'
        for hook, relative in (
            (PROTECT, os.path.join(*MIGRATIONS.split("/"), MIGRATION)),
            (FORMAT, os.path.join("frontend", "probe.ts")),
        ):
            with tempfile.TemporaryDirectory() as other:
                target = os.path.join(other, relative)
                os.makedirs(os.path.dirname(target))
                with open(target, "w", encoding="utf-8", newline="\n") as f:
                    f.write(content)
                for path in (target, target.lower(), target.upper(), os.path.join(ROOT + "-other", relative)):
                    with self.subTest(hook=os.path.basename(hook), path=path):
                        self.assertEqual(self.run_hook(hook, path), (0, "", ""))
                with open(target, encoding="utf-8", newline="") as f:
                    self.assertEqual(f.read(), content)


if __name__ == "__main__":
    unittest.main()
