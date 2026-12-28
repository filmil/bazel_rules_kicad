# SPDX-License-Identifier: Apache-2.0
"""krt_route's argument parsing, its seeding and its module directory, on
made-up input (the routing itself is tested by //tests/autoroute)."""

import os
import random
import shutil
import sys
import tempfile
import unittest
import uuid
from unittest import mock

import krt_route


class KrtRouteTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir, True)
        # A release root as krt_route checks it: route.py and the module.
        for rel in (("py_router", "route.py"), ("rust_router", "grid_router-linux-x86_64.so")):
            os.makedirs(os.path.join(self.dir, rel[0]), exist_ok=True)
            open(os.path.join(self.dir, *rel), "w").close()
        self.board = os.path.join(self.dir, "b.kicad_pcb")
        with open(self.board, "w") as f:
            f.write("(kicad_pcb)\n")
        self.env = mock.patch.dict(os.environ, {"KICAD_CLI": "/k/cli", "KICAD_PYTHON": "/k/py"})
        self.env.start()
        self.addCleanup(self.env.stop)

    def test_parse(self):
        (root, args, paths), err = krt_route.parse(["--krt_root", self.dir, "--", self.board, "out", "--nets", "A"])
        self.assertIsNone(err)
        self.assertEqual((root, args, paths), (os.path.abspath(self.dir), [self.board, "out", "--nets", "A"], []))

    def test_parse_pythonpath(self):
        a, b = os.path.join(self.dir, "py_router"), os.path.join(self.dir, "rust_router")
        (root, args, paths), err = krt_route.parse(
            ["--pythonpath", a, "--pythonpath", b, "--krt_root", self.dir, "--", self.board])
        self.assertIsNone(err)
        self.assertEqual(paths, [os.path.abspath(a), os.path.abspath(b)])
        for bad in (
            ["--pythonpath", os.path.join(self.dir, "none"), "--krt_root", self.dir, "--", self.board],  # missing
            ["--pythonpath", self.board, "--krt_root", self.dir, "--", self.board],  # a file, not a directory
            ["--pythonpath", "--krt_root", self.dir, "--", self.board],  # no value
        ):
            parsed, err = krt_route.parse(bad)
            self.assertIsNone(parsed, bad)
            self.assertTrue(err, bad)

    def test_put_first(self):
        # On sys.path only: route.py starts KiCad's own Python, which must
        # not see these wheels through PYTHONPATH.
        env = {k: v for k, v in os.environ.items() if k != "PYTHONPATH"}
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(sys, "path", ["/s"]):
            krt_route.put_first(["/a", "/b"])
            self.assertEqual(sys.path, ["/a", "/b", "/s"])
            self.assertNotIn("PYTHONPATH", os.environ)
            krt_route.put_first([])
            self.assertEqual(sys.path, ["/a", "/b", "/s"])

    def test_parse_errors(self):
        for argv in (
            [],
            ["--krt_root", self.dir, self.board],  # no --
            ["--krt_root", "--", self.board],  # no DIR
            ["--krt_root", self.dir, "x", "--", self.board],  # something before --
            ["--krt_root", self.dir, "--"],  # no BOARD
            ["--krt_root", self.dir, "--", os.path.join(self.dir, "none")],  # BOARD missing
        ):
            parsed, err = krt_route.parse(argv)
            self.assertIsNone(parsed, argv)
            self.assertTrue(err, argv)
        with mock.patch.dict(os.environ, {"KICAD_PYTHON": ""}):
            self.assertIn("KICAD_PYTHON", krt_route.parse(["--krt_root", self.dir, "--", self.board])[1])

    def test_parse_bad_root(self):
        os.remove(os.path.join(self.dir, "rust_router", "grid_router-linux-x86_64.so"))
        parsed, err = krt_route.parse(["--krt_root", self.dir, "--", self.board])
        self.assertIsNone(parsed)
        self.assertIn("grid_router-linux-x86_64.so", err)

    def test_seed(self):
        # seed() replaces uuid.uuid4 and reseeds random; put both back.
        self.addCleanup(setattr, uuid, "uuid4", uuid.uuid4)
        self.addCleanup(random.setstate, random.getstate())
        krt_route.seed(self.board)
        a = [uuid.uuid4() for _ in range(3)] + [random.random()]
        krt_route.seed(self.board)
        b = [uuid.uuid4() for _ in range(3)] + [random.random()]
        self.assertEqual(a, b)
        self.assertTrue(all(u.version == 4 and u.variant == uuid.RFC_4122 for u in a[:3]))
        self.assertEqual(len(set(a[:3])), 3)
        other = os.path.join(self.dir, "c.kicad_pcb")
        with open(other, "w") as f:
            f.write("(kicad_pcb (version 1))\n")
        krt_route.seed(other)
        self.assertNotEqual(uuid.uuid4(), a[0])

    def test_module_dir(self):
        so = os.path.join(self.dir, "rust_router", "grid_router-linux-x86_64.so")
        with mock.patch.dict(os.environ, {"PYTHONPATH": "/x"}), mock.patch.object(sys, "path", list(sys.path)):
            d = krt_route.module_dir(self.dir)
            self.addCleanup(shutil.rmtree, d, True)
            self.assertEqual(os.readlink(os.path.join(d, "grid_router.so")), so)
            self.assertEqual(sys.path[0], d)
            self.assertEqual(os.environ["PYTHONPATH"], d + os.pathsep + "/x")


if __name__ == "__main__":
    unittest.main()
