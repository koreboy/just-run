import unittest
import tempfile
from pathlib import Path
import app


class Smoke(unittest.TestCase):
    def test_sample(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "package.json").touch()
            self.assertEqual(app.inspect(d), ["package.json"])
