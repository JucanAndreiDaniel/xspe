#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Unit tests for tools/measure-host.py (pure stdlib, no GPU or compiler required)."""

import importlib.util
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

sys.dont_write_bytecode = True

REPO_ROOT = Path(__file__).resolve().parents[1]
SCRIPT = REPO_ROOT / "tools" / "measure-host.py"


def load_module():
    spec = importlib.util.spec_from_file_location("measure_host", str(SCRIPT))
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


MH = load_module()


SAMPLE_POOLBENCH = """\
threads 11 (with the caller: 12)
clock 5.203 cycles/ns
make  128400 ns = 668065 cycles
start 9945 ns = 51744 cycles
item  8.52 ns = 44.3 cycles
call  1.15 ns = 6.0 cycles
"""

SAMPLE_PLATPROBE_RUNS = [
    "(helper-handoff :latency 38574 :mad 1200 :p99 889526)\n"
    "(mux-wait :late 130778 :mad 800 :p99 1498657)\n"
    "(kernel-wait :cpu 3752)\n",
    "(helper-handoff :latency 37883 :mad 1100 :p99 901000)\n"
    "(mux-wait :late 128662 :mad 750 :p99 1400000)\n"
    "(kernel-wait :cpu 4911)\n",
    "(helper-handoff :latency 33569 :mad 900 :p99 850000)\n"
    "(mux-wait :late 133097 :mad 950 :p99 1550000)\n"
    "(kernel-wait :cpu 3404)\n",
]

SAMPLE_VULKANINFO = """\
==========
VULKANINFO
==========

Devices:
========
GPU0:
\tapiVersion         = 1.3.296
\tvendorID           = 0x1002
\tdeviceID           = 0x73df
\tdeviceType         = PHYSICAL_DEVICE_TYPE_DISCRETE_GPU
\tdeviceName         = AMD Radeon RX 6700 XT (RADV NAVI22)
\tdriverID           = DRIVER_ID_MESA_RADV
\tdriverName         = radv
\tdriverInfo         = Mesa 25.0.0
GPU1:
\tapiVersion         = 1.3.296
\tvendorID           = 0x10005
\tdeviceID           = 0x0000
\tdeviceType         = PHYSICAL_DEVICE_TYPE_CPU
\tdeviceName         = llvmpipe (LLVM 19.1.0, 256 bits)
\tdriverID           = DRIVER_ID_MESA_LLVMPIPE
\tdriverName         = llvmpipe
"""

SAMPLE_HOST = {
    "os_kind": "linux",
    "os_label": "Linux 6.18.60",
    "isa": "x86",
    "cpu_brand": "AMD Ryzen 5 7500F",
    "cpus": 12,
    "cc": "/usr/bin/clang",
    "cc_label": "clang 23.1.6",
    "march": "znver4",
    "cpu_model": "znver4",
    "has_cpu_model": True,
    "has_pool_row": True,
    "known_cpu_models": ["skl", "znver4"],
    "gpus": [
        {
            "index": "GPU0",
            "vendorID": "0x1002",
            "deviceID": "0x73df",
            "deviceName": "AMD Radeon RX 6700 XT (RADV NAVI22)",
            "driverName": "radv",
            "chip": "navi22",
            "family": "rdna2",
        }
    ],
    "date": "2026-12-20",
}


class MeasureHostTests(unittest.TestCase):
    def test_parse_and_format_poolbench(self):
        parsed = MH.parse_poolbench_output(SAMPLE_POOLBENCH)
        self.assertEqual(parsed["threads"], 12)
        self.assertAlmostEqual(parsed["clock_ghz"], 5.203)
        self.assertAlmostEqual(parsed["start_cycles"], 51744.0)
        self.assertAlmostEqual(parsed["item_cycles"], 44.3)
        self.assertAlmostEqual(parsed["call_cycles"], 6.0)

        sexp = MH.format_pool_entry(parsed, "znver4", SAMPLE_HOST)
        self.assertIn('("ZNVER4" :threads 12 :start 51744 :item 44 :call 6', sexp)
        self.assertIn("tools/ctil/tests/poolbench.c 2026-12-20", sexp)

    def test_poolbench_missing_fields_raises(self):
        with self.assertRaises(ValueError):
            MH.parse_poolbench_output("clock 3.0 cycles/ns\n")

    def test_parse_aggregate_and_format_platprobe(self):
        runs = [MH.parse_platprobe_output(txt) for txt in SAMPLE_PLATPROBE_RUNS]
        agg = MH.aggregate_platprobe_runs(runs)
        self.assertEqual(agg["nruns"], 3)
        self.assertEqual(agg["helper-handoff"]["median"], 37883)
        self.assertEqual(agg["helper-handoff"]["p99"], 889526)
        self.assertEqual(agg["mux-wait"]["median"], 130778)
        self.assertEqual(agg["mux-wait"]["p99"], 1498657)
        self.assertEqual(agg["kernel-wait"]["median"], 3752)

        rel, body = MH.format_platform_lisp(agg, SAMPLE_HOST, "znver4")
        self.assertEqual(rel, "src/hostisa/platform/unix-znver4.lisp")
        self.assertIn("(defhostcmd unix helper-handoff", body)
        self.assertIn(":cost (:cpu 37883 :p99 889526)", body)
        self.assertIn(":late 130778 :p99 1498657", body)
        self.assertIn(":cost (:cpu 3752)", body)

    def test_parse_vulkaninfo_and_aggregate_dest(self):
        gpus = MH.parse_vulkaninfo_summary(SAMPLE_VULKANINFO)
        self.assertEqual(len(gpus), 2)
        self.assertEqual(gpus[0]["vendorID"], "0x1002")
        self.assertEqual(gpus[0]["deviceID"], "0x73df")
        self.assertEqual(gpus[0]["driverName"], "radv")

        agg_out = (
            "142 rows from 5 runs of case set 1 -> out/vkcost.csv, out/device.txt\n"
            "its folder in tools/vkcost/results: amd/rdna2/navi22/73df-c5/radv/v1/reference (results/README.md)\n"
        )
        self.assertEqual(
            MH.parse_aggregate_destination(agg_out),
            "tools/vkcost/results/amd/rdna2/navi22/73df-c5/radv/v1/reference",
        )

    def test_select_steps_and_validation(self):
        self.assertEqual(MH.select_steps(SAMPLE_HOST, None, None), ["pool", "vkcost", "platform"])
        missing_host = dict(SAMPLE_HOST, has_cpu_model=False)
        self.assertEqual(MH.select_steps(missing_host, None, None), ["pool", "vkcost", "platform", "isameas"])
        self.assertEqual(MH.select_steps(SAMPLE_HOST, "pool,isameas", None), ["pool", "isameas"])
        self.assertEqual(MH.select_steps(missing_host, None, "vkcost,platform"), ["pool", "isameas"])
        with self.assertRaises(SystemExit):
            MH.select_steps(SAMPLE_HOST, "bogus", None)

    def test_render_summary_md(self):
        parsed = MH.parse_poolbench_output(SAMPLE_POOLBENCH)
        runs = [MH.parse_platprobe_output(txt) for txt in SAMPLE_PLATPROBE_RUNS]
        agg = MH.aggregate_platprobe_runs(runs)
        rel, plat_lisp = MH.format_platform_lisp(agg, SAMPLE_HOST, "znver4")
        results = {
            "pool": {"status": "measured", "sexp": MH.format_pool_entry(parsed, "znver4", SAMPLE_HOST)},
            "vkcost": {
                "status": "measured",
                "reference_dir": "/tmp/out/vkcost/reference",
                "suggested_dest": "tools/vkcost/results/amd/rdna2/navi22/73df-c5/radv/v1/reference",
            },
            "platform": {
                "status": "measured",
                "suggested_path": rel,
                "lisp_source": plat_lisp,
                "lisp_out": "/tmp/out/platform/unix-znver4.lisp",
            },
            "isameas": {"status": "skipped", "reason": "CPU model 'znver4' already committed"},
        }
        md = MH.render_summary_md(SAMPLE_HOST, results, Path("/tmp/out"))
        self.assertIn('("ZNVER4" :threads 12 :start 51744 :item 44 :call 6', md)
        self.assertIn("tools/vkcost/results/amd/rdna2/navi22/73df-c5/radv/v1/reference", md)
        self.assertIn("(defhostcmd unix helper-handoff", md)
        self.assertIn("cmake --build build --target cost_gen", md)

    def test_cli_dry_run_and_flags(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "out"
            p = subprocess.run(
                [
                    sys.executable, str(SCRIPT),
                    "--dry-run",
                    "--out", str(out_dir),
                    "--seeds", "3",
                    "--device", "0000:0c:00.0",
                    "--only", "pool,vkcost,platform,isameas",
                    "--build-dir", str(Path(tmp) / "bld"),
                ],
                capture_output=True, text=True, check=False,
            )
            self.assertEqual(p.returncode, 0, msg=p.stderr + p.stdout)
            self.assertIn("==> [pool]", p.stdout)
            self.assertIn("==> [vkcost]", p.stdout)
            self.assertIn("--seed 3", p.stdout)
            self.assertIn("--device 0000:0c:00.0", p.stdout)
            self.assertIn("aggregate.py", p.stdout)
            self.assertIn("fit.py", p.stdout)
            self.assertIn("==> [platform]", p.stdout)
            self.assertIn("==> [isameas]", p.stdout)
            self.assertIn("SUMMARY.md (dry-run preview)", p.stdout)
            self.assertIn("cost_gen", p.stdout)
            # --dry-run must not write files
            self.assertFalse(out_dir.exists())

    def test_is_msvc_cl(self):
        self.assertTrue(MH.is_msvc_cl("cl"))
        self.assertTrue(MH.is_msvc_cl("C:/MSVC/bin/cl.exe"))
        self.assertFalse(MH.is_msvc_cl("/usr/bin/clang"))
        self.assertFalse(MH.is_msvc_cl("clang-23"))
        self.assertFalse(MH.is_msvc_cl("gcc"))

    def test_cli_rejects_bad_step(self):
        p = subprocess.run(
            [sys.executable, str(SCRIPT), "--dry-run", "--only", "notastep"],
            capture_output=True, text=True, check=False,
        )
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("unknown step", p.stderr)

    def test_parse_and_format_placecal(self):
        sample_json = """{
  "schema": "xspe-silicon-cal-v1",
  "host_slug": "rx6700xt",
  "mock": false,
  "cpu": {"isa": "x86_64", "boost_ghz": 5.1680, "dram_gb_s": 42.5},
  "gpu": {
    "present": true,
    "name": "AMD Radeon RX 6700 XT (RADV NAVI22)",
    "vendor_id": "0x1002",
    "device_id": "0x73df",
    "topology": "discrete",
    "dispatch_us": 64.0,
    "warp_fadds_per_s": 2.01e11,
    "transfer_sweep": [{"kib": 256, "h2d_us": 42.0, "d2h_us": 44.0, "rt_us": 1266.3}],
    "legacy_place": {"k_ppm": 25683, "dispatch_units": 330637929, "window_units": 6544755200}
  }
}"""
        parsed = MH.parse_placecal_output(sample_json)
        self.assertTrue(parsed["gpu_present"])
        self.assertEqual(parsed["k_ppm"], 25683)
        self.assertEqual(parsed["dispatch_units"], 330637929)
        self.assertEqual(parsed["window_units"], 6544755200)
        self.assertAlmostEqual(parsed["fcpu_ghz"], 5.168)
        self.assertAlmostEqual(parsed["dispatch_us"], 64.0)
        self.assertAlmostEqual(parsed["window_us"], 1266.3)
        sexp = MH.format_placecal_sexp(parsed, SAMPLE_HOST)
        self.assertIn("(place-recalibrate 25683 330637929 6544755200)", sexp)

        # CPU-only JSON must degrade cleanly without raising ValueError
        cpu_only_json = '{"schema":"xspe-silicon-cal-v1","cpu":{"isa":"x86_64","boost_ghz":4.5},"gpu":{"present":false}}'
        parsed_cpu = MH.parse_placecal_output(cpu_only_json)
        self.assertFalse(parsed_cpu["gpu_present"])
        self.assertAlmostEqual(parsed_cpu["fcpu_ghz"], 4.5)
        self.assertIn("CPU-only calibration", MH.format_placecal_sexp(parsed_cpu, SAMPLE_HOST))

        # Current #4873 emit_text format (GPU-present and CPU-only)
        sample_text = (
            "=== xspe host-silicon calibration (rx6700xt) ===\n"
            "CPU: isa=x86_64 boost=5.168 GHz scalar=10.34 GFLOPS simd=82.69 GFLOPS dram=42.50 GB/s\n"
            "GPU: AMD Radeon RX 6700 XT (RADV NAVI22) (0x1002:0x73df, discrete, ts=10.000 ns)\n"
            "  dispatch D:   median 64.00 us (p10 58.10, p90 71.20)\n"
            "  compute F:    12864.00 GFLOPS (2.010e+11 warp-fadds/s, W=32)\n"
            "Legacy place.lisp: +place-k-ppm+ 25683, +place-dispatch-units+ 330637929, +place-window-units+ 6544755200\n"
        )
        parsed_txt = MH.parse_placecal_output(sample_text)
        self.assertEqual(parsed_txt["k_ppm"], 25683)
        self.assertAlmostEqual(parsed_txt["dispatch_us"], 64.0)
        parsed_txt_cpu = MH.parse_placecal_output(
            "CPU: isa=x86_64 boost=4.200 GHz scalar=8.40 GFLOPS\nGPU: none (CPU-only calibration)\n"
        )
        self.assertFalse(parsed_txt_cpu["gpu_present"])

        self.assertEqual(MH.select_steps(SAMPLE_HOST, "placecal", None), ["placecal"])
        with self.assertRaises(ValueError):
            MH.parse_placecal_output("GPU: incomplete\n")
        with self.assertRaises(ValueError):
            MH.parse_placecal_output('{"cpu":{}}')

        # Dry-run placecal uses --format json with no external glslc/-lvulkan dependency
        with tempfile.TemporaryDirectory() as tmp:
            p = subprocess.run(
                [sys.executable, str(SCRIPT), "--dry-run", "--out", str(Path(tmp) / "out"), "--only", "placecal"],
                capture_output=True, text=True, check=False,
            )
            self.assertEqual(p.returncode, 0, msg=p.stderr + p.stdout)
            self.assertIn("--format json", p.stdout)
            self.assertNotIn("glslangValidator", p.stdout)
            self.assertNotIn("-lvulkan", p.stdout)


class FindCCompilerTests(unittest.TestCase):
    """#2970: the compiler comes from --cc, never from the CC environment variable."""

    def test_cc_env_var_is_ignored(self):
        with unittest.mock.patch.dict("os.environ", {"CC": "/nonexistent-xspe-cc"}), \
                unittest.mock.patch.object(MH.shutil, "which", return_value=None) as which:
            found, label = MH.find_c_compiler(None)
        self.assertIsNone(found)
        self.assertEqual(label, "unknown")
        tried = [call.args[0] for call in which.call_args_list]
        self.assertEqual(tried, ["clang", "cc", "gcc", "cl"])

    def test_explicit_override_is_used(self):
        proc = unittest.mock.Mock(stdout="", stderr="")
        with unittest.mock.patch.object(
                MH.shutil, "which",
                side_effect=lambda name: "/custom/cc" if name == "/custom/cc" else None) as which, \
                unittest.mock.patch.object(MH.subprocess, "run", return_value=proc):
            found, label = MH.find_c_compiler("/custom/cc")
        self.assertEqual(found, "/custom/cc")
        self.assertEqual(label, "cc")
        which.assert_called_once_with("/custom/cc")


if __name__ == "__main__":
    unittest.main()
