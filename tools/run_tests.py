#!/usr/bin/env python3
"""Batch test runner for Codename: Compile Singularity (Godot 4.2.2).

Uses Python 3 standard library ONLY.
Implements anti-fake-pass evaluation verdicts:
  - ERROR: exit 0/1/2 with SCRIPT ERROR / ERROR: / Parse Error / Failed to load,
           or exit code 2 (argument/environment error)
  - EMPTY: gate test matched zero pass markers despite exit code 0
  - FAIL: exit code 1 or fail marker count > 0
  - TIMEOUT: exceeded timeout_sec
  - CRASH: exit code not in {0, 1, 2}
  - NONDETERMINISTIC: identical repeats (--repeat >= 2) differed in exit code
                      or normalized key output
  - SKIPPED: windowed test skipped in headless mode
  - PASS / DATA: clean pass for gate/windowed or clean data collection for experiment
"""

from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import datetime
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import time
from typing import Any

ERROR_KEYWORDS = (
    "SCRIPT ERROR",
    "ERROR:",
    "Parse Error",
    "Failed to load",
)

DEFAULT_IMPORT_WHITELIST = (
    "Custom cursor shape not supported by this display server",
    "blend 文件的导入",
    "Blender",
)

# Strip only ephemeral path/timing noise when comparing repeated deterministic runs
_NORM_PATTERNS = [
    re.compile(r"--out=\S+"),
    re.compile(r"out=\S+"),
    re.compile(r"SHOT_DIR=\S+"),
    re.compile(r"WROTE_CSV\s+\S+"),
    re.compile(r"WROTE_W5_CAUSAL\s+csv=\S+\s+json=\S+"),
    re.compile(r"WROTE_W4_DETOUR\s+\S+"),
    re.compile(r"WROTE_ECONOMY_CSV\s+\S+"),
    re.compile(r"P50=\d+\.\d+ms\s+P95=\d+\.\d+ms"),
    re.compile(r"\[INFO\].*ms\b"),
]


@dataclasses.dataclass
class SingleRunResult:
    run_index: int
    exit_code: int | None
    timed_out: bool
    duration_sec: float
    stdout: str
    stderr: str
    stdout_log: str
    stderr_log: str
    pass_count: int
    literal_pass_count: int
    fail_count: int
    error_lines: list[str]
    warning_lines: list[str]
    normalized_hash: str
    status: str
    command: list[str]


def _scan_error_lines(text: str, whitelist: tuple[str, ...] = ()) -> list[str]:
    hits: list[str] = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if any(w in line for w in whitelist):
            continue
        if any(k in line for k in ERROR_KEYWORDS):
            hits.append(line)
    return hits


def _scan_warning_lines(text: str) -> list[str]:
    return [line.strip() for line in text.splitlines() if "WARNING:" in line]


def _normalize_for_determinism(stdout: str, exit_code: int | None) -> str:
    kept: list[str] = [f"EXIT={exit_code}"]
    for raw in stdout.splitlines():
        line = raw.strip()
        if not line:
            continue
        # Skip Godot banner line
        if line.startswith("Godot Engine v"):
            continue
        for pat in _NORM_PATTERNS:
            line = pat.sub("<NORM>", line)
        kept.append(line)
    return hashlib.sha256("\n".join(kept).encode("utf-8", errors="replace")).hexdigest()


def _classify_single_run(
    *,
    category: str,
    exit_code: int | None,
    timed_out: bool,
    pass_count: int,
    fail_count: int,
    error_lines: list[str],
) -> str:
    if timed_out:
        return "TIMEOUT"
    if exit_code is None or exit_code not in (0, 1, 2):
        return "CRASH"
    if error_lines or exit_code == 2:
        return "ERROR"
    if exit_code == 1 or fail_count > 0:
        return "FAIL"
    if category == "gate" and pass_count == 0:
        return "EMPTY"
    if category == "experiment":
        return "DATA"
    return "PASS"


def _run_single_import_pass(
    godot_bin: str,
    project_dir: pathlib.Path,
    log_dir: pathlib.Path,
    pass_num: int,
    whitelist: tuple[str, ...],
    timeout_sec: int,
) -> dict[str, Any]:
    cmd = [godot_bin, "--headless", "--import", "--quit", "--path", str(project_dir)]
    t0 = time.perf_counter()
    timed_out = False
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout_sec,
        )
        rc = proc.returncode
        stdout = proc.stdout
        stderr = proc.stderr
    except subprocess.TimeoutExpired as exc:
        timed_out = True
        rc = None
        stdout = (exc.stdout or "") if isinstance(exc.stdout, str) else (exc.stdout or b"").decode("utf-8", "replace")
        stderr = (exc.stderr or "") if isinstance(exc.stderr, str) else (exc.stderr or b"").decode("utf-8", "replace")
    dt = round(time.perf_counter() - t0, 2)

    out_log = log_dir / f"_import_pass{pass_num}.stdout.txt"
    err_log = log_dir / f"_import_pass{pass_num}.stderr.txt"
    out_log.write_text(stdout, encoding="utf-8")
    err_log.write_text(stderr, encoding="utf-8")

    combined = stdout + "\n" + stderr
    errors = _scan_error_lines(combined, whitelist=whitelist)
    whitelisted_hits = [
        line.strip()
        for line in combined.splitlines()
        if line.strip() and any(w in line for w in whitelist)
    ]
    return {
        "pass": pass_num,
        "ok": (not timed_out) and (not errors),
        "timed_out": timed_out,
        "exit_code": rc,
        "duration_sec": dt,
        "error_lines": errors,
        "whitelisted_warnings": whitelisted_hits,
        "stdout_log": str(out_log),
        "stderr_log": str(err_log),
        "command": cmd,
    }


def run_import_check(
    godot_bin: str,
    project_dir: pathlib.Path,
    out_dir: pathlib.Path,
    whitelist: tuple[str, ...],
    timeout_sec: int = 120,
) -> dict[str, Any]:
    """Run two-pass headless import check using log-scanning instead of exit code.

    Why two passes:
      On cold starts without .godot/, Godot 4.2.2 parses autoload/GameState.gd
      before global class_name resources (EvolutionFormData/PortNodeData/PatchData)
      are written to .godot/global_script_class_cache.cfg, emitting transient Parse
      Errors during pass 1 while still exiting 0 on Linux (and exiting 1 with zero
      errors on Windows). Therefore pass 1 primes the cache, and pass 2's log scan
      determines whether the import is genuinely healthy.
    """
    log_dir = out_dir / "logs"
    log_dir.mkdir(parents=True, exist_ok=True)
    p1 = _run_single_import_pass(godot_bin, project_dir, log_dir, 1, whitelist, timeout_sec)
    p2 = _run_single_import_pass(godot_bin, project_dir, log_dir, 2, whitelist, timeout_sec)

    # Judge strictly by pass 2 after class_name cache has been generated
    return {
        "ok": p2["ok"],
        "timed_out": p1["timed_out"] or p2["timed_out"],
        "exit_code": p2["exit_code"],
        "exit_code_ignored_note": "Two-pass import: pass 1 primes .godot/global_script_class_cache.cfg; pass 2 log scan decides ok (exit code ignored per Godot 4.2.2 quirk).",
        "duration_sec": round(p1["duration_sec"] + p2["duration_sec"], 2),
        "error_lines": p2["error_lines"],
        "whitelisted_warnings": p2["whitelisted_warnings"],
        "stdout_log": p2["stdout_log"],
        "stderr_log": p2["stderr_log"],
        "command": p2["command"],
        "pass1": p1,
        "pass2": p2,
    }


def _current_platform() -> str:
    if sys.platform.startswith("win"):
        return "windows"
    if sys.platform.startswith("linux"):
        return "linux"
    if sys.platform == "darwin":
        return "macos"
    return sys.platform


def _validate_expected_fail(entry: dict[str, Any]) -> dict[str, Any] | None:
    ef = entry.get("expected_fail")
    if ef is None:
        return None
    if not isinstance(ef, dict):
        raise ValueError(f"test '{entry.get('name')}' expected_fail must be an object")
    platforms = ef.get("platforms")
    reason = ef.get("reason")
    baseline_ref = ef.get("baseline_ref")
    if not isinstance(platforms, list) or not platforms or not all(isinstance(p, str) and p.strip() for p in platforms):
        raise ValueError(f"test '{entry.get('name')}' expected_fail.platforms must be a non-empty list of strings")
    if not isinstance(reason, str) or not reason.strip():
        raise ValueError(f"test '{entry.get('name')}' expected_fail.reason must be a non-empty string")
    if not isinstance(baseline_ref, str) or not baseline_ref.strip():
        raise ValueError(f"test '{entry.get('name')}' expected_fail.baseline_ref must be a non-empty string")
    return {
        "platforms": [p.strip().lower() for p in platforms],
        "reason": reason.strip(),
        "baseline_ref": baseline_ref.strip(),
    }


def _execute_test_entry(
    entry: dict[str, Any],
    *,
    godot_bin: str,
    project_dir: pathlib.Path,
    out_dir: pathlib.Path,
    repeat: int,
    allow_windowed: bool,
    strict_pass_tag: bool,
    platform_name: str,
) -> dict[str, Any]:
    name: str = entry["name"]
    script: str = entry["script"]
    category: str = entry["category"]
    raw_args: list[str] = list(entry.get("args", []))
    timeout_sec: int = int(entry.get("timeout_sec", 120))
    seeds: list[int] = list(entry.get("seeds", []))
    expected_fail = _validate_expected_fail(entry)
    ef_applies = (expected_fail is not None and platform_name in expected_fail["platforms"])

    if strict_pass_tag:
        pass_pattern = r"\[PASS\]"
        fail_pattern = r"\[FAIL\]"
    else:
        pass_pattern = entry.get("pass_pattern", r"\[PASS\]")
        fail_pattern = entry.get("fail_pattern", r"\[FAIL\]")

    if category == "windowed" and not allow_windowed:
        return {
            "name": name,
            "script": script,
            "category": category,
            "seeds": seeds,
            "status": "SKIPPED",
            "reason": "windowed test skipped in headless mode (pass --allow-windowed to run)",
            "exit_code": None,
            "duration_sec": 0.0,
            "pass_count": 0,
            "literal_pass_count": 0,
            "fail_count": 0,
            "error_lines": [],
            "warning_lines": [],
            "nondeterministic": False,
            "runs": [],
            "command": [],
            "stdout_log": "",
            "stderr_log": "",
        }

    pass_re = re.compile(pass_pattern)
    fail_re = re.compile(fail_pattern)
    literal_pass_re = re.compile(r"\[PASS\]")

    log_dir = out_dir / "logs"
    log_dir.mkdir(parents=True, exist_ok=True)
    runs: list[SingleRunResult] = []
    use_headless = (category != "windowed")

    for r_idx in range(1, repeat + 1):
        art_dir = out_dir / "artifacts" / name if repeat == 1 else out_dir / "artifacts" / name / f"run{r_idx}"
        if any("{out_dir}" in a for a in raw_args):
            art_dir.mkdir(parents=True, exist_ok=True)
        resolved_args = [a.replace("{out_dir}", str(art_dir)) for a in raw_args]

        cmd = [godot_bin]
        if use_headless:
            cmd.append("--headless")
        cmd.extend(["--fixed-fps", "60", "--path", str(project_dir), "--script", script])
        if resolved_args:
            cmd.append("--")
            cmd.extend(resolved_args)

        t0 = time.perf_counter()
        timed_out = False
        try:
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout_sec,
            )
            rc = proc.returncode
            stdout = proc.stdout
            stderr = proc.stderr
        except subprocess.TimeoutExpired as exc:
            timed_out = True
            rc = None
            stdout = (exc.stdout or "") if isinstance(exc.stdout, str) else (exc.stdout or b"").decode("utf-8", "replace")
            stderr = (exc.stderr or "") if isinstance(exc.stderr, str) else (exc.stderr or b"").decode("utf-8", "replace")
        dt = round(time.perf_counter() - t0, 2)

        suffix = "" if repeat == 1 else f".run{r_idx}"
        out_log = log_dir / f"{name}{suffix}.stdout.txt"
        err_log = log_dir / f"{name}{suffix}.stderr.txt"
        out_log.write_text(stdout, encoding="utf-8")
        err_log.write_text(stderr, encoding="utf-8")

        pass_cnt = len(pass_re.findall(stdout))
        literal_pass_cnt = len(literal_pass_re.findall(stdout))
        fail_cnt = len(fail_re.findall(stdout))
        error_lines = _scan_error_lines(stdout + "\n" + stderr)
        warning_lines = _scan_warning_lines(stderr)
        norm_hash = _normalize_for_determinism(stdout, rc)
        status = _classify_single_run(
            category=category,
            exit_code=rc,
            timed_out=timed_out,
            pass_count=pass_cnt,
            fail_count=fail_cnt,
            error_lines=error_lines,
        )
        runs.append(
            SingleRunResult(
                run_index=r_idx,
                exit_code=rc,
                timed_out=timed_out,
                duration_sec=dt,
                stdout=stdout,
                stderr=stderr,
                stdout_log=str(out_log),
                stderr_log=str(err_log),
                pass_count=pass_cnt,
                literal_pass_count=literal_pass_cnt,
                fail_count=fail_cnt,
                error_lines=error_lines,
                warning_lines=warning_lines,
                normalized_hash=norm_hash,
                status=status,
                command=cmd,
            )
        )

    hashes = {r.normalized_hash for r in runs}
    nondeterministic = (repeat >= 2 and len(hashes) > 1)
    first = runs[0]

    # Pick worst status across repeats (or NONDETERMINISTIC if repeats were otherwise clean)
    precedence = ["TIMEOUT", "CRASH", "ERROR", "FAIL", "EMPTY", "NONDETERMINISTIC", "DATA", "PASS"]
    final_status = first.status
    for r in runs:
        if precedence.index(r.status) < precedence.index(final_status):
            final_status = r.status
    if nondeterministic and final_status in ("PASS", "DATA"):
        final_status = "NONDETERMINISTIC"

    # Platform-scoped XFAIL / XPASS handling.
    # Only a genuine FAIL is converted to XFAIL; ERROR/CRASH/TIMEOUT/EMPTY/NONDETERMINISTIC stay failures.
    raw_status = final_status
    if ef_applies:
        if final_status == "FAIL":
            final_status = "XFAIL"
        elif final_status == "PASS":
            final_status = "XPASS"

    return {
        "name": name,
        "script": script,
        "category": category,
        "seeds": seeds,
        "status": final_status,
        "raw_status": raw_status,
        "expected_fail": expected_fail if ef_applies else None,
        "exit_code": first.exit_code,
        "duration_sec": round(sum(r.duration_sec for r in runs), 2),
        "pass_count": first.pass_count,
        "literal_pass_count": first.literal_pass_count,
        "fail_count": first.fail_count,
        "pass_pattern": pass_pattern,
        "error_lines": first.error_lines[:20],
        "warning_lines": first.warning_lines[:10],
        "nondeterministic": nondeterministic,
        "command": first.command,
        "stdout_log": first.stdout_log,
        "stderr_log": first.stderr_log,
        "runs": [
            {
                "run_index": r.run_index,
                "status": r.status,
                "exit_code": r.exit_code,
                "duration_sec": r.duration_sec,
                "pass_count": r.pass_count,
                "fail_count": r.fail_count,
                "normalized_hash": r.normalized_hash,
                "stdout_log": r.stdout_log,
                "stderr_log": r.stderr_log,
            }
            for r in runs
        ],
    }


def _print_table(results: list[dict[str, Any]], import_check: dict[str, Any] | None) -> None:
    if import_check is not None:
        imp_state = "OK" if import_check["ok"] else "ERROR"
        p1_errs = len(import_check.get("pass1", {}).get("error_lines", []))
        p2_errs = len(import_check.get("error_lines", []))
        print(
            f"\n[IMPORT CHECK] status={imp_state} (2-pass; pass1_errors={p1_errs}, pass2_errors={p2_errs}) "
            f"pass2_rc={import_check['exit_code']} (ignored per policy) t={import_check['duration_sec']:.2f}s "
            f"whitelisted_warnings={len(import_check['whitelisted_warnings'])}"
        )
    print("\n" + "=" * 108)
    print(f"{'NAME':42s} {'CATEGORY':10s} {'STATUS':16s} {'RC':4s} {'TIME':7s} {'PASS':5s} {'FAIL':5s} {'ERR':4s}")
    print("-" * 108)
    for r in results:
        rc_str = "-" if r["exit_code"] is None else str(r["exit_code"])
        print(
            f"{r['name'][:42]:42s} {r['category']:10s} {r['status']:16s} "
            f"{rc_str:4s} {r['duration_sec']:6.2f}s {r['pass_count']:5d} {r['fail_count']:5d} {len(r['error_lines']):4d}"
        )
        if r.get("status") in ("XFAIL", "XPASS") and r.get("expected_fail"):
            ef = r["expected_fail"]
            print(f"    -> {r['status']}: {ef['reason']} ({ef['baseline_ref']})")
    print("=" * 108)
    counts: dict[str, int] = {}
    for r in results:
        counts[r["status"]] = counts.get(r["status"], 0) + 1
    summary_str = ", ".join(f"{k}={v}" for k, v in sorted(counts.items()))
    print(f"SUMMARY: total={len(results)} ({summary_str})")


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Godot 4.2.2 batch test runner with anti-fake-pass verdicts.")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"), help="Path to Godot binary (or GODOT_BIN env).")
    parser.add_argument("--project", default=str(repo_root), help="Godot project root path.")
    parser.add_argument("--manifest", default=str(repo_root / "tools" / "test_manifest.json"), help="Path to test_manifest.json.")
    parser.add_argument("--filter", dest="name_filter", default="", help="Substring filter matching test name or script.")
    parser.add_argument("--category", choices=("all", "gate", "experiment", "windowed"), default="all", help="Test category filter.")
    parser.add_argument("--out", default="", help="Output directory for logs, artifacts, and summary.json.")
    parser.add_argument("--jobs", type=int, default=1, help="Parallel worker count.")
    parser.add_argument("--repeat", type=int, default=1, help="Repeat each test N times to detect nondeterminism.")
    parser.add_argument("--import-first", action="store_true", help="Run headless import check before tests (log-scan policy).")
    parser.add_argument("--allow-windowed", action="store_true", help="Execute windowed tests instead of skipping them.")
    parser.add_argument("--strict-pass-tag", action="store_true", help="Require literal [PASS] even on structured-output gate tests.")
    args = parser.parse_args()

    if args.jobs < 1 or args.repeat < 1:
        print("ERROR: --jobs and --repeat must be >= 1", file=sys.stderr)
        return 2

    project_dir = pathlib.Path(args.project).resolve()
    manifest_path = pathlib.Path(args.manifest).resolve()
    if not manifest_path.is_file():
        print(f"ERROR: manifest not found: {manifest_path}", file=sys.stderr)
        return 2

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    whitelist = tuple(manifest.get("import_warning_whitelist", DEFAULT_IMPORT_WHITELIST))
    platform_name = _current_platform()

    try:
        for entry in manifest.get("tests", []):
            _validate_expected_fail(entry)
    except ValueError as exc:
        print(f"ERROR: invalid manifest: {exc}", file=sys.stderr)
        return 2

    ts = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    out_dir = pathlib.Path(args.out).resolve() if args.out else (project_dir / "test_outputs" / f"run_{ts}")
    out_dir.mkdir(parents=True, exist_ok=True)
    # Prevent Godot from importing test logs/CSVs/screenshots as game assets
    (out_dir / ".gdignore").touch(exist_ok=True)
    test_outputs_root = project_dir / "test_outputs"
    if test_outputs_root.exists():
        (test_outputs_root / ".gdignore").touch(exist_ok=True)

    tests: list[dict[str, Any]] = list(manifest.get("tests", []))
    if args.category != "all":
        tests = [t for t in tests if t.get("category") == args.category]
    if args.name_filter:
        needle = args.name_filter.lower()
        tests = [t for t in tests if needle in t.get("name", "").lower() or needle in t.get("script", "").lower()]

    if not tests:
        print("ERROR: no tests matched filter/category", file=sys.stderr)
        return 2

    import_check: dict[str, Any] | None = None
    if args.import_first:
        import_check = run_import_check(args.godot, project_dir, out_dir, whitelist)

    results: list[dict[str, Any]] = []
    if args.jobs == 1:
        for entry in tests:
            res = _execute_test_entry(
                entry,
                godot_bin=args.godot,
                project_dir=project_dir,
                out_dir=out_dir,
                repeat=args.repeat,
                allow_windowed=args.allow_windowed,
                strict_pass_tag=args.strict_pass_tag,
                platform_name=platform_name,
            )
            results.append(res)
            print(f"[{res['category']:10s}] {res['name']:42s} -> {res['status']:16s} ({res['duration_sec']:.2f}s)", flush=True)
    else:
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
            futs = [
                pool.submit(
                    _execute_test_entry,
                    entry,
                    godot_bin=args.godot,
                    project_dir=project_dir,
                    out_dir=out_dir,
                    repeat=args.repeat,
                    allow_windowed=args.allow_windowed,
                    strict_pass_tag=args.strict_pass_tag,
                    platform_name=platform_name,
                )
                for entry in tests
            ]
            for fut in concurrent.futures.as_completed(futs):
                res = fut.result()
                results.append(res)
                print(f"[{res['category']:10s}] {res['name']:42s} -> {res['status']:16s} ({res['duration_sec']:.2f}s)", flush=True)
        order = {entry["name"]: i for i, entry in enumerate(tests)}
        results.sort(key=lambda r: order.get(r["name"], 9999))

    _print_table(results, import_check)

    gate_failures = [r["name"] for r in results if r["category"] == "gate" and r["status"] not in ("PASS", "XFAIL")]
    xpasses = [r["name"] for r in results if r["status"] == "XPASS"]
    xfails = [r["name"] for r in results if r["status"] == "XFAIL"]
    import_failed = (import_check is not None and not import_check["ok"])
    overall_exit = 0 if (not gate_failures and not import_failed) else 1

    status_counts: dict[str, int] = {}
    for r in results:
        status_counts[r["status"]] = status_counts.get(r["status"], 0) + 1

    summary_payload = {
        "timestamp": datetime.datetime.now().isoformat(timespec="seconds"),
        "platform": platform_name,
        "godot_bin": args.godot,
        "project": str(project_dir),
        "manifest": str(manifest_path),
        "category": args.category,
        "filter": args.name_filter,
        "repeat": args.repeat,
        "jobs": args.jobs,
        "allow_windowed": args.allow_windowed,
        "strict_pass_tag": args.strict_pass_tag,
        "import_check": import_check,
        "status_counts": status_counts,
        "xfails": xfails,
        "xpasses": xpasses,
        "gate_failures": gate_failures,
        "overall_exit_code": overall_exit,
        "tests": results,
    }
    summary_path = out_dir / "summary.json"
    summary_path.write_text(json.dumps(summary_payload, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Summary JSON written to: {summary_path}")
    if gate_failures:
        print(f"Gate failures ({len(gate_failures)}): {', '.join(gate_failures)}")
    if import_failed:
        print("Import check FAILED (see logs/_import_pass2.stderr.txt)")
    return overall_exit


if __name__ == "__main__":
    sys.exit(main())
