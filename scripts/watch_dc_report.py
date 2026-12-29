#!/usr/bin/env python3
"""Watch Spectre run.raw files and open the MOS-region report after DC finishes."""
import argparse
import os
import subprocess
import sys
import time
from pathlib import Path


def newest(root: Path):
    files = list(root.glob("**/run.raw/dcOpInfo.info"))
    return max(files, key=lambda p: p.stat().st_mtime_ns) if files else None


def open_report(path: Path):
    for command in (("xdg-open", str(path)), ("open", str(path))):
        try:
            subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
        except FileNotFoundError:
            continue


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--watch-root", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--interval", type=float, default=2.0)
    ap.add_argument("--skill-dir", default=str(Path(__file__).resolve().parents[1]))
    ap.add_argument("--pid-file")
    args = ap.parse_args()

    root = Path(args.watch_root).expanduser()
    out = Path(args.out).expanduser()
    parser = Path(args.skill_dir) / "scripts" / "report_mos_regions.py"
    pid_file = Path(args.pid_file) if args.pid_file else out / ".mos_region_watch.pid"
    out.mkdir(parents=True, exist_ok=True)

    # Atomic lock prevents accidental duplicate watchers from opening two reports.
    try:
        fd = os.open(pid_file, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        os.write(fd, str(os.getpid()).encode())
        os.close(fd)
    except FileExistsError:
        print(f"watcher already running: {pid_file}")
        return 0

    try:
        current = newest(root)
        baseline = (current.stat().st_mtime_ns, current.stat().st_size) if current else None
        print(f"watching {root}; baseline={current or 'none'}", flush=True)
        candidate = None
        stable = 0
        while True:
            path = newest(root)
            if path and path.exists():
                sig = (path.stat().st_mtime_ns, path.stat().st_size)
                if baseline is not None and path == current and sig <= baseline:
                    candidate, stable = None, 0
                elif candidate != (path, sig):
                    candidate, stable = (path, sig), 0
                else:
                    stable += 1
                if candidate and stable >= 1:
                    print(f"DC result stable: {path}", flush=True)
                    result = subprocess.run([
                        sys.executable, str(parser), str(path), "-o", str(out)
                    ], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    universal_newlines=True)
                    print(result.stdout, end="", flush=True)
                    if result.returncode == 0:
                        html = out / "mos_regions.html"
                        print(f"opening {html}", flush=True)
                        open_report(html)
                    return result.returncode
            time.sleep(max(args.interval, 0.5))
    finally:
        try:
            pid_file.unlink()
        except FileNotFoundError:
            pass


if __name__ == "__main__":
    raise SystemExit(main())
