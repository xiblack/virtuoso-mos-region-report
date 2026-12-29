#!/usr/bin/env python3
"""Parse Cadence Spectre DC operating-point results (ASCII or binary PSF) and
report every MOS instance across single runs or multi-corner ADE XL / Maestro
simulation histories. Compatible with Python 3.6+ (including CentOS/RHEL EDA hosts)."""

import argparse
import csv
import html
import json
import math
import os
import re
import shutil
import sqlite3
import subprocess
import tempfile
from pathlib import Path


def _find_psf_binary():
    found = shutil.which("psf")
    if found:
        return found
    for env_var in ("CDSHOME", "CDS_INST_DIR", "CDS_ROOT", "IC_HOME"):
        root = os.environ.get(env_var)
        if root:
            for rel in ("bin/psf", "tools/bin/psf", "tools.lnx86/bin/psf"):
                cand = Path(root) / rel
                if cand.is_file():
                    return str(cand)
    # Rely on PATH or standard Cadence environment variables (CDSHOME / CDS_INST_DIR / CDS_ROOT).
    return None


def read_psfascii(src):
    """Return ASCII PSF text; transparently convert binary PSF via Cadence `psf`."""
    raw = src.read_bytes()
    if b"\x00" not in raw[:128]:
        return raw.decode("utf-8", errors="replace")
    psf_bin = _find_psf_binary()
    if not psf_bin:
        raise RuntimeError(
            "%s is binary PSF and Cadence `psf` converter was not found on PATH" % src
        )
    fd, tmp_name = tempfile.mkstemp(prefix="vbr_psf_", suffix=".txt")
    os.close(fd)
    tmp_path = Path(tmp_name)
    try:
        proc = subprocess.run(
            [psf_bin, "-i", str(src), "-o", str(tmp_path)],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            universal_newlines=True,
            timeout=60,
        )
        if proc.returncode != 0 or not tmp_path.is_file():
            err = (proc.stderr or proc.stdout or "").strip()
            raise RuntimeError("psf conversion failed for %s: %s" % (src, err))
        return tmp_path.read_text(encoding="utf-8", errors="replace")
    finally:
        try:
            tmp_path.unlink()
        except OSError:
            pass


def mos_schemas(text):
    """Find every MOS device STRUCT schema in the PSF TYPE section."""
    type_sec = text.split("VALUE\n", 1)[0]
    schemas = {}
    pat = re.compile(r'"([^"]+)"\s+STRUCT\((.*?)\)\s+PROP\(\s*"key"\s+"inst"', re.S)
    for m in pat.finditer(type_sec):
        dev_type, body = m.groups()
        fields = re.findall(r'^"([^"\\]+)"\s+(?:FLOAT|INT)', body, re.M)
        fset = set(fields)
        if {"region", "vgs", "vds", "ids"}.issubset(fset):
            schemas[dev_type] = fields
    return schemas


def props_schema(text):
    """Backward-compatible helper returning the primary MOS schema field list."""
    schemas = mos_schemas(text)
    if "bsim3v3" in schemas:
        return schemas["bsim3v3"]
    if schemas:
        return next(iter(schemas.values()))
    raise ValueError("MOS TYPE schema (with region/vgs/vds/ids) not found")


def records(text, schemas_or_names):
    if isinstance(schemas_or_names, list):
        schemas = {"bsim3v3": schemas_or_names}
    else:
        schemas = schemas_or_names
    body = text.split("VALUE\n", 1)[1] if "VALUE\n" in text else ""
    out = []
    if not schemas:
        return out
    type_alt = "|".join(re.escape(k) for k in schemas)
    pat = re.compile(
        r'"([^"]+)"\s+"(' + type_alt + r')"\s*\((.*?)\)\s*PROP\((.*?)\)',
        re.S,
    )
    for m in pat.finditer(body):
        path, dev_type, vals, props = m.groups()
        names = schemas[dev_type]
        nums = []
        for line in vals.splitlines():
            s = line.strip()
            if re.fullmatch(
                r"[+\-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+\-]?\d+)?|[+\-]?(?:NaN|Inf)",
                s,
                re.I,
            ):
                nums.append(float(s))
        d = {k: (nums[i] if i < len(nums) else None) for i, k in enumerate(names)}
        model = re.search(r'"model"\s+"([^"]+)"', props)
        parts = path.split(".")
        reg = d.get("region")
        d.update(
            path=path,
            hierarchy=".".join(parts[:-1]),
            instance=parts[-1],
            model=model.group(1) if model else "",
            device_type=dev_type,
            region=int(reg) if reg is not None and not math.isnan(reg) else None,
        )
        out.append(d)
    return out


def fmt(v):
    if v is None:
        return ""
    if isinstance(v, float) and math.isnan(v):
        return "NaN"
    return ("%.8g" % v) if isinstance(v, float) else str(v)


def json_safe(v):
    if isinstance(v, float) and math.isnan(v):
        return None
    if isinstance(v, dict):
        return {k: json_safe(x) for k, x in v.items()}
    if isinstance(v, list):
        return [json_safe(x) for x in v]
    return v


def load_rdb_point_corners(rdb_path):
    """Read ADE XL / Maestro .rdb SQLite mapping of pointID -> corner name."""
    if not rdb_path or not rdb_path.is_file():
        return {}
    mapping = {}
    try:
        con = sqlite3.connect("file:%s?mode=ro" % rdb_path, uri=True)
        cur = con.cursor()
        rows = cur.execute(
            "SELECT p.pointID, COALESCE(NULLIF(c.name, ''), 'Nominal') "
            "FROM point p LEFT JOIN corner c ON p.cornerID = c.cornerID"
        ).fetchall()
        for pid, cname in rows:
            mapping[int(pid)] = str(cname)
        con.close()
    except Exception:
        return {}
    return mapping


def discover_history_dcop_files(history_dir):
    """Find all dcOpInfo.info files under an ADE XL / Maestro history directory."""
    found = list(history_dir.rglob("psf/dcOpInfo.info"))
    found.extend(history_dir.rglob("run.raw/dcOpInfo.info"))
    seen = set()
    unique = []
    for p in found:
        rp = p.resolve()
        if rp not in seen:
            seen.add(rp)
            unique.append(p)

    def sort_key(p):
        rel = p.relative_to(history_dir).parts
        pid = int(rel[0]) if rel and rel[0].isdigit() else 10**9
        return (pid, str(rel))

    unique.sort(key=sort_key)
    return unique


def infer_corner_and_test(src, history_dir, rdb_corners):
    """Determine (corner_label, test_name) for a dcOpInfo.info file."""
    if history_dir is None:
        corner = src.parent.parent.name if src.parent.name in ("run.raw", "psf") else "nominal"
        return corner, ""
    rel = src.relative_to(history_dir).parts
    point_id = None
    test_name = ""
    if len(rel) >= 4 and rel[0].isdigit():
        point_id = int(rel[0])
        test_name = rel[1]
    elif len(rel) == 3 and rel[0].isdigit():
        point_id = int(rel[0])
    elif len(rel) == 3 and rel[1] in ("psf", "run.raw"):
        return rel[0], ""
    elif len(rel) == 2 and rel[0] in ("psf", "run.raw"):
        return "Nominal", ""

    if point_id is not None:
        corner = rdb_corners.get(point_id) or ("point_%d" % point_id)
        return corner, test_name
    return src.parent.parent.name, test_name


def parse_sources(sources, history_dir=None, rdb_path=None):
    rdb_corners = load_rdb_point_corners(rdb_path)
    meta_pairs = [infer_corner_and_test(src, history_dir, rdb_corners) for src in sources]
    distinct_tests = {t for _, t in meta_pairs if t}
    multi_test = len(distinct_tests) > 1

    all_rows = []
    dev_types = set()
    corners_seen = []
    for src, (corner, test_name) in zip(sources, meta_pairs):
        label = ("%s/%s" % (test_name, corner)) if (multi_test and test_name) else corner
        text = read_psfascii(src)
        schemas = mos_schemas(text)
        if not schemas:
            continue
        rows = records(text, schemas)
        for row in rows:
            row["corner"] = label
            row["test"] = test_name
            dev_types.add(row.get("device_type", "bsim3v3"))
        if rows and label not in corners_seen:
            corners_seen.append(label)
        all_rows.extend(rows)
    return all_rows, corners_seen, sorted(dev_types)


def write_outputs(out, rows, source_desc, corners, dev_types, history_name="", design=""):
    out.mkdir(parents=True, exist_ok=True)
    keys = [
        "path",
        "hierarchy",
        "instance",
        "model",
        "region",
        "ids",
        "vgs",
        "vds",
        "vbs",
        "vth",
        "vdsat",
        "gm",
        "gds",
        "gmoverid",
        "corner",
    ]
    with (out / "mos_regions.csv").open("w", newline="\n") as f:
        w = csv.DictWriter(f, fieldnames=keys, lineterminator="\n")
        w.writeheader()
        w.writerows({k: fmt(r.get(k)) for k in keys} for r in rows)

    bad = [r for r in rows if r.get("region") != 2]
    meta = {
        "source": source_desc,
        "design": design,
        "history": history_name,
        "device_type": ",".join(dev_types) if dev_types else "bsim3v3",
        "corner_count": len(corners),
        "corners": corners,
        "mos_count": len(rows),
        "non_region2_count": len(bad),
        "records": rows,
    }
    (out / "mos_regions.json").write_text(
        json.dumps(json_safe(meta), indent=2, allow_nan=False)
    )

    title_suffix = " - ".join(x for x in (design, history_name) if x)
    title = ("MOS DC operating regions (%s)" % title_suffix) if title_suffix else "MOS DC operating regions"
    head = (
        '<!doctype html><meta charset="utf-8"><title>%s</title>'
        "<style>body{font:14px sans-serif;margin:24px}table{border-collapse:collapse;width:100%%}"
        "th,td{border:1px solid #ccc;padding:5px;text-align:right}th{background:#eee;position:sticky;top:0}"
        "td:first-child,td:nth-child(2),td:nth-child(3),td:nth-child(4),td:last-child{text-align:left}"
        ".bad{background:#ffd9d9}.ok{background:#eaffea}button,input{margin:4px;padding:6px}</style>"
        "<h1>%s</h1>"
    ) % (html.escape(title), html.escape(title))
    head += (
        "<p>Source: <code>%s</code> | Corners: %d | MOS rows: %d | region != 2: <b>%d</b></p>"
        '<button onclick="showBad()">Show region != 2</button>'
        '<button onclick="showAll()">Show all</button>'
        '<input id="q" placeholder="filter corner/hierarchy/instance/model" oninput="filterText()">'
        '<table id="t"><thead><tr>%s</tr></thead><tbody>'
    ) % (
        html.escape(source_desc),
        len(corners),
        len(rows),
        len(bad),
        "".join("<th>%s</th>" % k for k in keys),
    )
    for r in rows:
        cls = "bad" if r.get("region") != 2 else "ok"
        search = (r["path"] + " " + r["model"] + " " + r.get("corner", "")).lower()
        head += (
            '<tr class="%s" data-region="%s" data-text="%s">%s</tr>'
            % (
                cls,
                r.get("region"),
                html.escape(search),
                "".join("<td>%s</td>" % html.escape(fmt(r.get(k))) for k in keys),
            )
        )
    head += (
        "</tbody></table><script>"
        "function showBad(){document.querySelectorAll('tbody tr').forEach(x=>x.style.display=x.dataset.region==='2'?'none':'');}"
        "function showAll(){document.querySelectorAll('tbody tr').forEach(x=>x.style.display='');}"
        "function filterText(){let q=document.getElementById('q').value.toLowerCase();"
        "document.querySelectorAll('tbody tr').forEach(x=>x.style.display=x.dataset.text.includes(q)?'':'none');}"
        "showBad();</script>"
    )
    (out / "mos_regions.html").write_text(head)

    c_preview = ", ".join(corners[:8]) + ("..." if len(corners) > 8 else "")
    lines = [
        "Source: %s" % source_desc,
        "Corners: %d (%s)" % (len(corners), c_preview),
        "MOS count: %d" % len(rows),
        "region != 2: %d" % len(bad),
    ]
    for r in bad[:40]:
        lines.append(
            "FLAG [%s] region=%s %s model=%s ids=%s vgs=%s vds=%s"
            % (
                r.get("corner", "nominal"),
                r["region"],
                r["path"],
                r["model"],
                fmt(r.get("ids")),
                fmt(r.get("vgs")),
                fmt(r.get("vds")),
            )
        )
    if len(bad) > 40:
        lines.append("... (%d more flagged rows; see CSV/HTML/Virtuoso table)" % (len(bad) - 40))
    (out / "mos_regions_summary.txt").write_text("\n".join(lines) + "\n")
    return lines


def main():
    ap = argparse.ArgumentParser(
        description="Parse Spectre DC operating-point results into MOS region reports."
    )
    ap.add_argument("dcopinfo", nargs="?", help="single dcOpInfo.info file")
    ap.add_argument("-o", "--out", default="mos_region_report", help="output directory")
    ap.add_argument("--run-root", help="pick the newest dcOpInfo.info under DIR")
    ap.add_argument(
        "--history-dir",
        help="ADE XL / Maestro history results directory (parses all corners/points)",
    )
    ap.add_argument("--rdb", help="optional ADE XL / Maestro .rdb SQLite file for corner names")
    ap.add_argument("--history-name", default="", help="history label for metadata/title")
    ap.add_argument("--design", default="", help="lib/cell/view label for metadata/title")
    a = ap.parse_args()

    out = Path(a.out)
    if a.history_dir:
        hdir = Path(a.history_dir)
        sources = discover_history_dcop_files(hdir)
        if not sources:
            raise SystemExit("No psf/dcOpInfo.info or run.raw/dcOpInfo.info found under %s" % hdir)
        rdb_path = Path(a.rdb) if a.rdb else Path(str(hdir) + ".rdb")
        rows, corners, dev_types = parse_sources(sources, history_dir=hdir, rdb_path=rdb_path)
        if not rows:
            raise SystemExit("Found %d dcOpInfo.info file(s) under %s but no MOS records" % (len(sources), hdir))
        lines = write_outputs(
            out,
            rows,
            source_desc=str(hdir),
            corners=corners,
            dev_types=dev_types,
            history_name=a.history_name or hdir.name,
            design=a.design,
        )
        print("\n".join(lines))
        return

    if a.run_root:
        candidates = list(Path(a.run_root).glob("**/run.raw/dcOpInfo.info"))
        candidates.extend(Path(a.run_root).glob("**/psf/dcOpInfo.info"))
        if not candidates:
            raise SystemExit("No dcOpInfo.info found under " + a.run_root)
        src = max(candidates, key=lambda p: p.stat().st_mtime)
    elif a.dcopinfo:
        src = Path(a.dcopinfo)
    else:
        raise SystemExit("provide dcOpInfo path, --run-root, or --history-dir")

    rows, corners, dev_types = parse_sources([src])
    lines = write_outputs(
        out,
        rows,
        source_desc=str(src),
        corners=corners,
        dev_types=dev_types,
        history_name=a.history_name,
        design=a.design,
    )
    print("\n".join(lines))


if __name__ == "__main__":
    main()
