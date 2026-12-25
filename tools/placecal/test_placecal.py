#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Unit tests for tools/placecal/placecal.c (pure stdlib, no GPU required).

Compiles tools/placecal/placecal.c into a temporary directory, validates:
  1. Deterministic --mock JSON ("xspe-silicon-cal-v1") & Lisp exports
  2. Monotone transfer sweeps, finite positive CPU-vs-GPU crossover thresholds, zero PII
  3. Built-in programmatic SPIR-V 1.0 module magic/header (and spirv-val if present)
  4. Real --cpu-only --quick hardware probe sanity on the current host
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True

TOOL_DIR = Path(__file__).resolve().parent
SRC = TOOL_DIR / "placecal.c"
CC_OVERRIDE = None


def find_compiler():
    if CC_OVERRIDE:
        return CC_OVERRIDE
    for cand in (os.environ.get("CC"), "clang", "gcc", "cc"):
        if cand and shutil.which(cand):
            return cand
    return None


def balanced_sexp(text: str) -> bool:
    depth = 0
    in_str = False
    in_comment = False
    esc = False
    for ch in text:
        if in_comment:
            if ch == "\n":
                in_comment = False
            continue
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            continue
        if ch == ";":
            in_comment = True
        elif ch == '"':
            in_str = True
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth < 0:
                return False
    return depth == 0 and not in_str


class PlacecalTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cc = find_compiler()
        if not cc:
            raise unittest.SkipTest("no C compiler available")
        cls._tmp = tempfile.TemporaryDirectory(prefix="placecal-test-")
        cls.tmp_dir = Path(cls._tmp.name)
        exe = "placecal.exe" if os.name == "nt" else "placecal"
        cls.bin_path = cls.tmp_dir / exe
        if Path(cc).name.lower() in ("cl", "cl.exe"):
            cmd = [cc, "/nologo", "/O2", "/W4", str(SRC), f"/Fe:{cls.bin_path}"]
        else:
            cmd = [cc, "-std=c99", "-O2", "-Wall", "-Wextra", "-Werror", str(SRC), "-o", str(cls.bin_path)]
            if os.name != "nt":
                cmd.extend(["-ldl", "-lm"])
        p = subprocess.run(cmd, capture_output=True, text=True)
        if p.returncode != 0:
            raise AssertionError(f"compile failed ({cc}):\n{p.stdout}\n{p.stderr}")

    @classmethod
    def tearDownClass(cls):
        if hasattr(cls, "_tmp"):
            cls._tmp.cleanup()

    def run_cal(self, *args):
        p = subprocess.run([str(self.bin_path), *args], capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, f"placecal {args} failed:\n{p.stdout}\n{p.stderr}")
        return p.stdout

    def test_mock_json_deterministic_and_valid(self):
        out1 = self.run_cal("--mock", "--format", "json")
        out2 = self.run_cal("--mock", "--format", "json")
        self.assertEqual(out1, out2, "--mock JSON must be byte-deterministic")
        data = json.loads(out1)
        self.assertEqual(data["schema"], "xspe-silicon-cal-v1")
        self.assertTrue(data["mock"])
        self.assertEqual(data["host_slug"], "mock-silicon")
        self.assertEqual(len(data["cpu"]["ops"]), 7)
        self.assertEqual(len(data["cpu"]["memcpy_sweep"]), 4)
        gpu = data["gpu"]
        self.assertTrue(gpu["present"])
        self.assertEqual(gpu["topology"], "discrete")
        self.assertGreater(gpu["gflops"], 0.0)
        self.assertAlmostEqual(gpu["h2d_fit"]["launch_us"], 20.0, places=2)
        self.assertAlmostEqual(gpu["h2d_fit"]["per_kib_us"], 0.08, places=4)
        self.assertAlmostEqual(gpu["d2h_fit"]["launch_us"], 25.0, places=2)
        self.assertAlmostEqual(gpu["d2h_fit"]["per_kib_us"], 0.10, places=4)
        # Crossover counts must be strictly positive and non-decreasing with payload size
        cross = gpu["crossover_64op"]
        self.assertEqual(len(cross), 6)
        for i, pt in enumerate(cross):
            self.assertGreater(pt["items"], 0)
            if i > 0:
                self.assertGreaterEqual(pt["items"], cross[i - 1]["items"])
        # Zero PII / local paths
        self.assertNotRegex(out1, r"(/home/|/Users/|[A-Za-z]:\\)")

    def test_mock_lisp_exports_all_registries(self):
        out = self.run_cal("--mock", "--host-name", "Test_Host/01", "--format", "lisp")
        self.assertTrue(balanced_sexp(out), "emitted Lisp has unbalanced parentheses")
        self.assertIn("(in-package :core)", out)
        self.assertIn("(defcostmodel test-host-01-cpu", out)
        self.assertIn("(define-pass-host :test-host-01", out)
        self.assertIn(":architecture :heterogeneous", out)
        self.assertIn(":transfers ((:host :device", out)
        self.assertIn("(define-buffer-host :test-host-01", out)
        self.assertNotRegex(out, r"(/home/|/Users/|[A-Za-z]:\\)")

    def test_builtin_spv_modules(self):
        spv_dir = self.tmp_dir / "spv"
        spv_dir.mkdir(exist_ok=True)
        self.run_cal("--dump-spv", str(spv_dir))
        for name in ("empty.spv", "fadd.spv"):
            p = spv_dir / name
            self.assertTrue(p.exists())
            raw = p.read_bytes()
            self.assertGreaterEqual(len(raw), 20)
            self.assertEqual(len(raw) % 4, 0)
            magic = int.from_bytes(raw[0:4], "little")
            self.assertEqual(magic, 0x07230203, f"{name}: bad SPIR-V magic")
            if shutil.which("spirv-val"):
                v = subprocess.run(["spirv-val", "--target-env", "vulkan1.0", str(p)],
                                   capture_output=True, text=True)
                self.assertEqual(v.returncode, 0, f"spirv-val failed on {name}:\n{v.stdout}\n{v.stderr}")

    def test_live_cpu_only_quick(self):
        out = self.run_cal("--cpu-only", "--quick", "--format", "json")
        data = json.loads(out)
        self.assertEqual(data["schema"], "xspe-silicon-cal-v1")
        self.assertFalse(data["mock"])
        self.assertFalse(data["gpu"]["present"])
        self.assertGreater(data["cpu"]["boost_ghz"], 0.1)
        self.assertGreater(data["cpu"]["dram_gb_s"], 0.1)
        self.assertGreater(data["passplan_ps"]["cpu_item_ps"], 0)
        lisp = self.run_cal("--cpu-only", "--quick", "--format", "lisp")
        self.assertTrue(balanced_sexp(lisp))
        self.assertIn(":architecture :cpu", lisp)


if __name__ == "__main__":
    args = sys.argv[1:]
    if len(args) >= 2 and args[0] == "--cc":
        CC_OVERRIDE = args[1]
        args = args[2:]
    unittest.main(argv=[sys.argv[0], *args], verbosity=2)
