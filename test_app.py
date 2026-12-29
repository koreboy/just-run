import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import app


def archive(files):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)
    return buf.getvalue()


class Tests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.src = self.base / "project"
        self.src.mkdir()
        self.work = self.base / "work"

    def local(self):
        return app.prepare(str(self.src), self.work)

    def test_inspect(self):
        (self.src / "package.json").touch()
        self.assertEqual(app.inspect(self.src), ["package.json"])
        self.assertTrue(self.local().reason)

    def test_urls(self):
        self.assertEqual(app.repository("https://github.com/abc/xyz.git"), "abc/xyz")
        for url in ("http://github.com/a/b", "https://github.com.evil.test/a/b",
                    "https://github.com/a/..", "https://github.com/a/b/tree/test"):
            with self.assertRaises(ValueError):
                app.repository(url)

    @patch("app.download")
    def test_pinned(self, fetch):
        sha = "a" * 40
        fetch.side_effect = [json.dumps({"sha": sha}), archive({"abc-demo/main.py": "raise Exception()"})]
        plan = app.prepare("https://github.com/abc/demo", self.work)
        self.assertEqual(fetch.call_args.args[0], "https://api.github.com/repos/abc/demo/zipball/" + sha)
        self.assertEqual(plan.entries, ["main.py"])

    def test_unsafe(self):
        for path in ("a/../run.py", "a/NUL.txt", "a/C:boot", "/etc/file", "a/a\\b", "a/b."):
            with self.assertRaises(ValueError):
                app.unpack(archive({path: "x"}), self.src)

    def test_link(self):
        link = zipfile.ZipInfo("tree/app.py")
        link.external_attr = 0o120777 << 16
        with self.assertRaises(ValueError):
            app.unpack(archive({link: "somewhere"}), self.src)

    def test_bad_requirement(self):
        (self.src / "main.py").touch()
        (self.src / "requirements.txt").write_text("--extra-index-url https://example.org")
        with self.assertRaises(ValueError):
            app.execute(self.local(), "main.py", self.fail)

    def test_plan(self):
        for p in ("app.py", "main.py", ".env", "private.key"):
            (self.src / p).touch()
        (self.src / "requirements.txt").write_text("demo==1.2 # example")
        plan = self.local()
        self.assertFalse((plan.root / ".env").exists())
        self.assertFalse((plan.root / "private.key").exists())
        calls = []
        app.execute(plan, "app.py", lambda s, args, wd: calls.append(args))
        self.assertEqual(len(calls), 3)
        self.assertEqual(calls[1][-1], "demo==1.2")
        self.assertIn("--only-binary=:all:", calls[1])
        self.assertEqual(calls[2][-1], "app.py")

    def test_entry(self):
        (self.src / "main.py").touch()
        with self.assertRaises(ValueError):
            app.execute(self.local(), "../other.py", self.fail)

    def test_demo(self):
        plan = app.prepare("", self.work, demo=True)
        output = []
        def run(stage, args, folder):
            output.append(subprocess.check_output(args, cwd=folder, timeout=90).decode())
        app.execute(plan, "main.py", run)
        self.assertIn("True", output[-1])

    def test_sample(self):
        plan = app.prepare("sample", self.work)
        output = []
        def run(stage, args, folder):
            output.append(subprocess.check_output(args, cwd=folder, timeout=90).decode())
        app.execute(plan, "main.py", run)
        self.assertIn("Virtual environment: True", output[-1])
        self.assertIn("Manifest: True", output[-1])


class LanguageTests(unittest.TestCase):
    def test_switch_preserves_inspected_copy(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(app, "LANG", "ko"):
            root = Path(tmp)
            (root / "project").mkdir()
            plan = app.prepare(str(root / "project"), root / "work")
            self.assertIn("분석 전용", plan.summary())
            app.LANG = "en"
            self.assertIn("Inspect only", plan.summary())
            self.assertIn("Local project · project", plan.summary())
            self.assertEqual(len(list((root / "work").iterdir())), 1)

    def test_demo_language(self):
        with patch.object(app, "LANG", "ko"):
            self.assertIn("성공", app.demo_code())
            app.LANG = "en"
            self.assertIn("successfully", app.demo_code())
