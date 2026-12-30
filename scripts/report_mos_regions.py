#!/usr/bin/env python3
"""Parse Cadence Spectre DC operating-point results (ASCII or binary PSF) and
report every MOS instance across single runs or multi-corner ADE XL / Maestro
simulation histories. Compatible with Python 3.6+ (including CentOS/RHEL EDA hosts)."""

import argparse
import ast
import csv
import html
import json
import math
import operator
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


def parse_tokens(spec):
    if not spec:
        return []
    return [t.strip().lower() for t in re.split(r"[\s,;]+", spec) if t.strip()]


def matches_include_exclude(path, include_tokens, exclude_tokens):
    low = (path or "").lower()
    if include_tokens and not any(tok in low for tok in include_tokens):
        return False
    if exclude_tokens and any(tok in low for tok in exclude_tokens):
        return False
    return True


RULE_LABELS = {
    "vds_vdsat": "|Vds|-|Vdsat|(V)",
    "vds_vov": "|Vds|-|Vov|(V)",
    "vov": "|Vgs|-|Vth|(V)",
    "vds_ratio": "|Vds|/|Vdsat|",
    "gmoverid": "gm/Id(1/V)",
    "custom": "Custom",
}

_LABEL_TO_RULE = {v.lower(): k for k, v in RULE_LABELS.items()}
for _k in list(RULE_LABELS.keys()):
    _LABEL_TO_RULE[_k] = _k
# Backward-compatible aliases
_LABEL_TO_RULE.update({
    "|vds|-|vdsat|(mv)": "vds_vdsat",
    "vds-vdsat(v)[n+/p-]": "vds_vdsat",
    "vds-vdsat(mv)[n+/p-]": "vds_vdsat",
    "vds/vdsat[n+/p-]": "vds_ratio",
    "|vds|-|vov|(mv)": "vds_vov",
    "vds-vov(v)[n+/p-]": "vds_vov",
    "vds-vov(mv)[n+/p-]": "vds_vov",
    "|vgs|-|vth|(mv)": "vov",
    "vgs-vth(v)[n+/p-]": "vov",
    "vgs-vth(mv)[n+/p-]": "vov",
})


def detect_mos_type(model, instance="", vth=None, vdsat=None, ids=None):
    """Classify a MOS device as 'PMOS' or 'NMOS' for sign-aware checks."""
    m = (model or "").strip().lower()
    if re.search(r"(pmos|pfet|pch)", m) or re.match(
        r"^p([0-9_]|svt|lvt|hvt|ulvt|rvt|io|core|hv|lv)", m
    ):
        return "PMOS"
    if re.search(r"(nmos|nfet|nch)", m) or re.match(
        r"^n([0-9_]|svt|lvt|hvt|ulvt|rvt|io|core|hv|lv|at)", m
    ):
        return "NMOS"
    inst = (instance or "").strip().lower()
    if re.match(r"^mp($|[0-9_])", inst):
        return "PMOS"
    if re.match(r"^mn($|[0-9_])", inst):
        return "NMOS"
    if _finite(vth) and abs(vth) > 1e-6:
        return "PMOS" if vth < 0 else "NMOS"
    if _finite(vdsat) and abs(vdsat) > 1e-6:
        return "PMOS" if vdsat < 0 else "NMOS"
    if _finite(ids) and abs(ids) > 1e-15:
        return "PMOS" if ids < 0 else "NMOS"
    return "NMOS"

_SAFE_BINOPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.Pow: operator.pow,
}
_SAFE_UNARYOPS = {
    ast.UAdd: operator.pos,
    ast.USub: operator.neg,
    ast.Not: operator.not_,
}
_SAFE_CMPOPS = {
    ast.Lt: operator.lt,
    ast.LtE: operator.le,
    ast.Gt: operator.gt,
    ast.GtE: operator.ge,
    ast.Eq: operator.eq,
    ast.NotEq: operator.ne,
}
_SAFE_FUNCS = {
    "abs": abs,
    "min": min,
    "max": max,
    "sqrt": math.sqrt,
}
_OP_FUNCS = {
    "<": operator.lt,
    "<=": operator.le,
    ">": operator.gt,
    ">=": operator.ge,
}


def normalize_rule_name(rule):
    key = (rule or "vds_vdsat").strip().lower()
    return _LABEL_TO_RULE.get(key, "vds_vdsat")


def normalize_op_name(op):
    s = (op or "<").strip()
    return s if s in _OP_FUNCS else "<"


def _normalize_expr_for_python(expr):
    s = (expr or "").strip()
    if not s:
        return ""
    # Protect logical OR '||' before converting mathematical '|expr|' to 'abs(expr)'
    s = s.replace("||", " __OR__ ")
    s = re.sub(r"\|([^|]+)\|", r"abs(\1)", s)
    s = s.replace("__OR__", " or ").replace("&&", " and ")
    s = re.sub(r"!(?!=)", " not ", s)
    return s


def _eval_ast_node(node, env):
    if isinstance(node, ast.Expression):
        return _eval_ast_node(node.body, env)
    if hasattr(ast, "Constant") and isinstance(node, ast.Constant):
        if isinstance(node.value, (int, float, bool)):
            return node.value
        raise ValueError("Unsupported constant")
    if isinstance(node, ast.Num):
        return node.n
    if hasattr(ast, "NameConstant") and isinstance(node, ast.NameConstant):
        if isinstance(node.value, bool):
            return node.value
        raise ValueError("Unsupported name constant")
    if isinstance(node, ast.Name):
        name = node.id.lower()
        if name in env:
            val = env[name]
            if val is None or (isinstance(val, float) and math.isnan(val)):
                raise ValueError("NaN variable: %s" % name)
            return val
        raise ValueError("Unknown variable: %s" % node.id)
    if isinstance(node, ast.UnaryOp):
        op_fn = _SAFE_UNARYOPS.get(type(node.op))
        if not op_fn:
            raise ValueError("Unsupported unary operator")
        return op_fn(_eval_ast_node(node.operand, env))
    if isinstance(node, ast.BinOp):
        op_fn = _SAFE_BINOPS.get(type(node.op))
        if not op_fn:
            raise ValueError("Unsupported binary operator")
        left = float(_eval_ast_node(node.left, env))
        right = float(_eval_ast_node(node.right, env))
        return op_fn(left, right)
    if isinstance(node, ast.BoolOp):
        if isinstance(node.op, ast.And):
            res = True
            for v in node.values:
                res = bool(_eval_ast_node(v, env))
                if not res:
                    return False
            return True
        if isinstance(node.op, ast.Or):
            for v in node.values:
                if bool(_eval_ast_node(v, env)):
                    return True
            return False
        raise ValueError("Unsupported boolean operator")
    if isinstance(node, ast.Compare):
        left = _eval_ast_node(node.left, env)
        for op_node, comp in zip(node.ops, node.comparators):
            op_fn = _SAFE_CMPOPS.get(type(op_node))
            if not op_fn:
                raise ValueError("Unsupported comparison operator")
            right = _eval_ast_node(comp, env)
            if not op_fn(left, right):
                return False
            left = right
        return True
    if isinstance(node, ast.Call):
        if not isinstance(node.func, ast.Name):
            raise ValueError("Unsupported call target")
        fn = _SAFE_FUNCS.get(node.func.id.lower())
        if not fn:
            raise ValueError("Unsupported function: %s" % node.func.id)
        args = [_eval_ast_node(a, env) for a in node.args]
        return fn(*args)
    raise ValueError("Unsupported expression node: %s" % type(node).__name__)


def compile_custom_expr(expr):
    py_expr = _normalize_expr_for_python(expr)
    if not py_expr:
        return None
    return ast.parse(py_expr, mode="eval")


def fmt_sci(v):
    if v is None:
        return ""
    if isinstance(v, float) and math.isnan(v):
        return "NaN"
    return ("%.4e" % v) if isinstance(v, (int, float)) else str(v)


def describe_margin_rule(rule="vds_vdsat", op="<", val=0.05, expr="", expr_err=False):
    rkey = normalize_rule_name(rule)
    op = normalize_op_name(op)
    if rkey == "custom" and expr_err:
        return "Custom [invalid expr]"
    if rkey == "custom" and (expr or "").strip():
        clean = (expr or "").strip()
        if any(tok in clean for tok in ("<", ">", "==", "!=", "&&", "||", " and ", " or ")):
            return "Custom: %s" % clean
        return "Custom(%s) %s %.3e" % (clean, op, val)
    lbl = RULE_LABELS.get(rkey, "|Vds|-|Vdsat|(V)")
    return "%s %s %.3e" % (lbl, op, val)


def _finite(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and not math.isnan(v) and not math.isinf(v)


def enrich_margin_and_status(
    rows,
    margin_val=0.05,
    margin_rule="vds_vdsat",
    margin_op="<",
    margin_expr="",
):
    """Compute unified absolute-value saturation margin metrics (SI Volts) and
    status (FLAG / WARN / OK) so NMOS (+) and PMOS (-) devices are screened
    uniformly without needing separate PMOS/NMOS rules."""
    rkey = normalize_rule_name(margin_rule)
    op = normalize_op_name(margin_op)
    cmp_fn = _OP_FUNCS[op]
    compiled_expr = None
    expr_err = False
    if rkey == "custom" and (margin_expr or "").strip():
        try:
            compiled_expr = compile_custom_expr(margin_expr)
        except Exception:
            compiled_expr = None
            expr_err = True

    for r in rows:
        vds = r.get("vds")
        vdsat = r.get("vdsat")
        vgs = r.get("vgs")
        vth = r.get("vth")
        ids = r.get("ids")
        gm = r.get("gm")
        gds = r.get("gds")
        gmoverid = r.get("gmoverid")
        reg = r.get("region")

        mos_type = detect_mos_type(
            r.get("model", ""), r.get("instance", ""), vth=vth, vdsat=vdsat, ids=ids
        )
        is_pmos = mos_type == "PMOS"
        pol = -1.0 if is_pmos else 1.0
        r["mos_type"] = mos_type

        margin_v = None
        ratio = None
        vov = None
        if _finite(vds) and _finite(vdsat):
            vds_abs = abs(vds)
            vdsat_abs = abs(vdsat)
            margin_v = vds_abs - vdsat_abs
            ratio = (vds_abs / vdsat_abs) if vdsat_abs > 1e-12 else 999.0
        if _finite(vgs) and _finite(vth):
            vov = abs(vgs) - abs(vth)

        r["vds_margin"] = margin_v

        metric = margin_v
        is_warn = False

        if rkey == "vds_vdsat":
            metric = margin_v
            if _finite(metric):
                is_warn = cmp_fn(metric, margin_val)
        elif rkey == "vds_ratio":
            metric = ratio
            if _finite(metric):
                is_warn = cmp_fn(metric, margin_val)
        elif rkey == "vds_vov":
            if _finite(vds) and _finite(vov):
                metric = abs(vds) - vov
                is_warn = cmp_fn(metric, margin_val)
        elif rkey == "vov":
            if _finite(vov):
                metric = vov
                is_warn = cmp_fn(metric, margin_val)
        elif rkey == "gmoverid":
            metric = abs(gmoverid) if _finite(gmoverid) else None
            if _finite(metric):
                is_warn = cmp_fn(metric, margin_val)
        elif rkey == "custom" and compiled_expr is not None:
            env = {
                "vds": vds,
                "vdsat": vdsat,
                "vgs": vgs,
                "vth": vth,
                "vov": vov,
                "vds_eff": abs(vds) if _finite(vds) else None,
                "vdsat_eff": abs(vdsat) if _finite(vdsat) else None,
                "vgs_eff": abs(vgs) if _finite(vgs) else None,
                "vth_eff": abs(vth) if _finite(vth) else None,
                "pol": pol,
                "sign": pol,
                "nmos": not is_pmos,
                "pmos": is_pmos,
                "is_nmos": 0 if is_pmos else 1,
                "is_pmos": 1 if is_pmos else 0,
                "ids": ids,
                "id": ids,
                "gm": gm,
                "gds": gds,
                "gmoverid": abs(gmoverid) if _finite(gmoverid) else None,
                "region": reg,
                "margin": margin_v,
                "ratio": ratio,
                "thresh": margin_val,
            }
            try:
                val = _eval_ast_node(compiled_expr, env)
                if isinstance(val, bool):
                    metric = margin_v
                    is_warn = val
                elif _finite(val):
                    metric = float(val)
                    is_warn = cmp_fn(metric, margin_val)
            except Exception:
                metric = margin_v
                is_warn = False

        r["margin_metric"] = metric
        if reg != 2:
            r["status"] = "FLAG"
        elif is_warn:
            r["status"] = "WARN"
        else:
            r["status"] = "OK"
    return rows


def parse_sources(
    sources,
    history_dir=None,
    rdb_path=None,
    margin_val=0.05,
    margin_rule="vds_vdsat",
    margin_op="<",
    margin_expr="",
    include_spec="",
    exclude_spec="",
):
    rdb_corners = load_rdb_point_corners(rdb_path)
    meta_pairs = [infer_corner_and_test(src, history_dir, rdb_corners) for src in sources]
    distinct_tests = {t for _, t in meta_pairs if t}
    multi_test = len(distinct_tests) > 1
    inc_toks = parse_tokens(include_spec)
    exc_toks = parse_tokens(exclude_spec)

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
        filtered_rows = []
        for row in rows:
            if not matches_include_exclude(row.get("path", ""), inc_toks, exc_toks):
                continue
            row["corner"] = label
            row["test"] = test_name
            dev_types.add(row.get("device_type", "bsim3v3"))
            filtered_rows.append(row)
        if filtered_rows and label not in corners_seen:
            corners_seen.append(label)
        all_rows.extend(filtered_rows)
    enrich_margin_and_status(
        all_rows,
        margin_val=margin_val,
        margin_rule=margin_rule,
        margin_op=margin_op,
        margin_expr=margin_expr,
    )
    return all_rows, corners_seen, sorted(dev_types)


def write_outputs(
    out,
    rows,
    source_desc,
    corners,
    dev_types,
    history_name="",
    design="",
    margin_val=0.05,
    margin_rule="vds_vdsat",
    margin_op="<",
    margin_expr="",
    include_spec="",
    exclude_spec="",
):
    out.mkdir(parents=True, exist_ok=True)
    rkey = normalize_rule_name(margin_rule)
    op = normalize_op_name(margin_op)
    expr_err = False
    if rkey == "custom" and (margin_expr or "").strip():
        try:
            compile_custom_expr(margin_expr)
        except Exception:
            expr_err = True
    rule_desc = describe_margin_rule(rkey, op, margin_val, margin_expr, expr_err=expr_err)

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
        "vds_margin",
        "status",
        "mos_type",
    ]
    with (out / "mos_regions.csv").open("w", encoding="utf-8", newline="\n") as f:
        w = csv.DictWriter(f, fieldnames=keys, lineterminator="\n")
        w.writeheader()
        w.writerows({k: fmt(r.get(k)) for k in keys} for r in rows)

    bad = [r for r in rows if r.get("status") == "FLAG"]
    warns = [r for r in rows if r.get("status") == "WARN"]
    meta = {
        "source": source_desc,
        "design": design,
        "history": history_name,
        "device_type": ",".join(dev_types) if dev_types else "bsim3v3",
        "margin_rule": rkey,
        "margin_op": op,
        "margin_val": margin_val,
        "margin_expr": margin_expr,
        "margin_rule_desc": rule_desc,
        "display_format": "scientific_SI",
        "include": include_spec,
        "exclude": exclude_spec,
        "corner_count": len(corners),
        "corners": corners,
        "mos_count": len(rows),
        "non_region2_count": len(bad),
        "low_margin_warn_count": len(warns),
        "records": rows,
    }
    (out / "mos_regions.json").write_text(
        json.dumps(json_safe(meta), indent=2, allow_nan=False),
        encoding="utf-8",
    )

    title_suffix = " - ".join(x for x in (design, history_name) if x)
    title = ("MOS DC operating regions (%s)" % title_suffix) if title_suffix else "MOS DC operating regions"
    rule_opts = "".join(
        '<option value="%s"%s>%s</option>'
        % (k, " selected" if k == rkey else "", html.escape(lbl))
        for k, lbl in RULE_LABELS.items()
    )
    op_opts = "".join(
        '<option value="%s"%s>%s</option>'
        % (html.escape(o), " selected" if o == op else "", html.escape(o))
        for o in ("<", "<=", ">", ">=")
    )
    html_cols = [
        ("status", "Status"),
        ("corner", "Corner"),
        ("path", "Hierarchy / device"),
        ("model", "Model"),
        ("mos_type", "Type"),
        ("region", "Region"),
        ("margin_metric", "Margin(V)"),
        ("ids", "Ids"),
        ("vgs", "Vgs"),
        ("vds", "Vds"),
        ("vth", "Vth"),
        ("vdsat", "Vdsat"),
        ("gm", "Gm"),
        ("gds", "Gds"),
        ("gmoverid", "Gm/Id"),
    ]
    sci_cols = {"margin_metric", "ids", "vgs", "vds", "vth", "vdsat", "gm", "gds", "gmoverid"}
    head = (
        '<!doctype html><meta charset="utf-8"><title>%s</title>'
        "<style>body{font:14px sans-serif;margin:24px}table{border-collapse:collapse;width:100%%}"
        "th,td{border:1px solid #ccc;padding:5px;text-align:right}th{background:#eee;position:sticky;top:0}"
        "td:nth-child(1),td:nth-child(2),td:nth-child(3),td:nth-child(4),td:nth-child(5){text-align:left}"
        ".bad{background:#ffd9d9}.warn{background:#fff3cd}.ok{background:#eaffea}"
        "button,input,select{margin:4px;padding:6px}.bar{margin:6px 0}</style>"
        "<h1>%s</h1>"
    ) % (html.escape(title), html.escape(title))
    head += (
        '<p id="summary">Source: <code>%s</code> | Corners: %d | MOS rows: %d | '
        'FLAG (region != 2): <b>%d</b> | WARN (%s): <b>%d</b></p>'
        '<div class="bar">'
        '<button onclick="setMode(\'issues\')">FLAG + WARN</button>'
        '<button onclick="setMode(\'flag\')">Only FLAG</button>'
        '<button onclick="setMode(\'warn\')">Only WARN</button>'
        '<button onclick="setMode(\'all\')">Show All</button>'
        '<button onclick="toggleHelp()">Help / 中文使用说明</button>'
        ' Include: <input id="inc" value="%s" placeholder="e.g. I_EA, I_BGR" oninput="applyAll()">'
        ' Exclude: <input id="exc" value="%s" placeholder="e.g. I_DIG, MN_SU" oninput="applyAll()">'
        '</div><div class="bar">'
        'WARN Rule: <select id="rule" onchange="onRuleChange()">%s</select>'
        ' Op: <select id="op" onchange="applyAll()">%s</select>'
        ' Thresh: <input id="mv" type="text" value="%.3e" style="width:90px" oninput="applyAll()">'
        ' Custom Expr: <input id="expr" value="%s" style="width:380px" placeholder="|vds| - 1.2*|vdsat|  or  |vds|-|vdsat|<0.1 || |vds|/|vdsat|<1.25" oninput="onExprEdit()">'
        '</div>'
        '<div id="helpbox" style="display:none;background:#f8f9fa;border:1px solid #cbd5e1;padding:14px;margin:8px 0;font-size:13px;line-height:1.65">'
        '<b>一、状态与绝对值筛选说明（统一 SI 科学计数法，不区分 PMOS/NMOS）：</b><br>'
        '• <code>FLAG</code> = <code>region != 2</code>（0=截止，1=线性，2=饱和，3=亚阈值，4=击穿）；<code>WARN</code> = <code>region == 2</code> 且触发下方预警规则。<br>'
        '• 因 Spectre 对 NMOS 输出正值、对 PMOS 输出负值，所有内置 <code>WARN Rule</code> 均采用<b>绝对值</b>（<code>|Vds|-|Vdsat|</code>、<code>|Vds|-|Vov|</code>、<code>|Vgs|-|Vth|</code>、<code>|Vds|/|Vdsat|</code>）统一筛选，表格仍保留原始正负号。<br>'
        '<b>二、Custom Expr 表达式两种写法：</b><br>'
        '• <b>数值型</b>（不含比较/逻辑符）：计算结果更新到 <code>Margin(V)</code> 列，并与左侧 <code>Op + Thresh</code> 比较触发 WARN。例：<code>|vds| - 1.2*|vdsat|</code>、<code>|vdsat|</code>、<code>gm / gds</code>。<br>'
        '• <b>布尔型</b>（含 <code>&lt; &lt;= &gt; &gt;= == != &amp;&amp; ||</code>）：条件为真直接触发 WARN。例：<code>|vds| - |vdsat| &lt; 100e-3 || |vds|/|vdsat| &lt; 1.25</code>、<code>margin &lt; 0.1 &amp;&amp; gmoverid &gt; 12</code>。<br>'
        '<b>三、全部可用关键字（大小写不敏感，SI 国际单位：电压 V / 电流 A / 电导 S）：</b><br>'
        '• 原始带符号量（建议套 <code>|...|</code> 或 <code>abs()</code>）：<code>vds</code>、<code>vdsat</code>、<code>vgs</code>、<code>vth</code>、<code>ids</code>（别名 <code>id</code>）。<br>'
        '• 预计算绝对值/衍生量（NMOS 与 PMOS 统一为正）：<code>vds_eff</code>(=|vds|)、<code>vdsat_eff</code>(=|vdsat|)、<code>vgs_eff</code>(=|vgs|)、<code>vth_eff</code>(=|vth|)、<code>margin</code>(=|vds|-|vdsat|)、<code>ratio</code>(=|vds|/|vdsat|)、<code>vov</code>(=|vgs|-|vth|)。<br>'
        '• 小信号与其他：<code>gm</code>、<code>gds</code>、<code>gmoverid</code>(=|gm/Id|)、<code>region</code>、<code>thresh</code>。<br>'
        '• 运算符与函数：<code>+ - * / **</code>、<code>|x|</code> / <code>abs(x)</code>、<code>min()</code>、<code>max()</code>、<code>sqrt()</code>、<code>&lt; &lt;= &gt; &gt;= == !=</code>、<code>&amp;&amp;/and</code>、<code>||/or</code>、<code>!/not</code>。<br>'
        '<b>四、避坑与筛选：</b>电压单位为 V（50mV 写 <code>50e-3</code> 或 <code>0.05</code>），请勿写无绝对值的 <code>vds - vdsat</code>（PMOS 为负）。<code>Include</code>/<code>Exclude</code> 支持逗号/分号/空格分隔多关键字（如 Exclude：<code>I_DIG, MN_SU, MN_PULL</code>）。'
        '</div>'
        '<table id="t"><thead><tr>%s</tr></thead><tbody>'
    ) % (
        html.escape(source_desc),
        len(corners),
        len(rows),
        len(bad),
        html.escape(rule_desc),
        len(warns),
        html.escape(include_spec),
        html.escape(exclude_spec),
        rule_opts,
        op_opts,
        margin_val,
        html.escape(margin_expr),
        "".join("<th>%s</th>" % html.escape(lbl) for _, lbl in html_cols),
    )
    for r in rows:
        st = r.get("status", "OK")
        cls = "bad" if st == "FLAG" else ("warn" if st == "WARN" else "ok")
        search = (r["path"] + " " + r["model"] + " " + r.get("mos_type", "") + " " + r.get("corner", "")).lower()
        row_attrs = (
            'data-region="%s" data-mostype="%s" data-vds="%s" data-vdsat="%s" data-vgs="%s" '
            'data-vth="%s" data-ids="%s" data-gm="%s" data-gds="%s" data-gmoverid="%s" data-text="%s"'
        ) % (
            r.get("region"),
            r.get("mos_type", "NMOS"),
            fmt(r.get("vds")),
            fmt(r.get("vdsat")),
            fmt(r.get("vgs")),
            fmt(r.get("vth")),
            fmt(r.get("ids")),
            fmt(r.get("gm")),
            fmt(r.get("gds")),
            fmt(r.get("gmoverid")),
            html.escape(search),
        )
        cells = []
        for k, _ in html_cols:
            val = r.get(k)
            if k in sci_cols and _finite(val):
                cells.append("<td>%s</td>" % fmt_sci(val))
            else:
                cells.append("<td>%s</td>" % html.escape(fmt(val)))
        head += '<tr class="%s" %s>%s</tr>' % (cls, row_attrs, "".join(cells))
    head += (
        "</tbody></table><script>"
        "let mode='issues';"
        "const DEF={vds_vdsat:['<','5.000e-02'],vds_vov:['<','5.000e-02'],vov:['<','5.000e-02'],vds_ratio:['<','1.200e+00'],gmoverid:['>','2.000e+01']};"
        "function toks(v){return v.toLowerCase().split(/[\\s,;]+/).filter(Boolean);}"
        "function setMode(m){mode=m;applyAll();}"
        "function toggleHelp(){const el=document.getElementById('helpbox');el.style.display=el.style.display==='none'?'block':'none';}"
        "function onRuleChange(){const r=document.getElementById('rule').value;"
        "if(DEF[r]){document.getElementById('op').value=DEF[r][0];document.getElementById('mv').value=DEF[r][1];}"
        "else if(r==='custom'&&!document.getElementById('expr').value.trim()){"
        "document.getElementById('expr').value='|vds| - 1.2*|vdsat|';}"
        "applyAll();}"
        "function onExprEdit(){if(document.getElementById('expr').value.trim())document.getElementById('rule').value='custom';applyAll();}"
        "function cmp(a,op,b){return op==='<'?a<b:(op==='<='?a<=b:(op==='>'?a>b:a>=b));}"
        "function evalCustom(expr,e){"
        "let s=expr.toLowerCase().replace(/\\|\\|/g,' __OR__ ').replace(/\\|([^|]+)\\|/g,'abs($1)').replace(/__OR__/g,'||').replace(/\\band\\b/g,'&&').replace(/\\bor\\b/g,'||').replace(/\\bnot\\b/g,'!');"
        "if(!/^[a-z0-9_+\\-*/().<>=!&|\\s]+$/.test(s))return null;"
        "const fn=new Function('vds','vdsat','vgs','vth','vov','vds_eff','vdsat_eff','vgs_eff','vth_eff',"
        "'pol','sign','nmos','pmos','is_nmos','is_pmos','ids','id','gm','gds','gmoverid','region','margin','ratio','thresh','abs','min','max','sqrt','return ('+s+');');"
        "return fn(e.vds,e.vdsat,e.vgs,e.vth,e.vov,e.vds_eff,e.vdsat_eff,e.vgs_eff,e.vth_eff,"
        "e.pol,e.pol,e.nmos,e.pmos,e.nmos?1:0,e.pmos?1:0,e.ids,e.ids,e.gm,e.gds,e.gmoverid,e.region,e.margin,e.ratio,e.thresh,Math.abs,Math.min,Math.max,Math.sqrt);}"
        "function applyAll(){"
        "const rule=document.getElementById('rule').value;"
        "const op=document.getElementById('op').value;"
        "let thresh=parseFloat(document.getElementById('mv').value);if(isNaN(thresh))thresh=0.05;"
        "const expr=document.getElementById('expr').value.trim();"
        "const inc=toks(document.getElementById('inc').value);"
        "const exc=toks(document.getElementById('exc').value);"
        "let shown=0,fCnt=0,wCnt=0,exprErr=false;"
        "document.querySelectorAll('tbody tr').forEach(x=>{"
        "const reg=parseInt(x.dataset.region,10);"
        "const pmos=x.dataset.mostype==='PMOS',nmos=!pmos,pol=pmos?-1:1;"
        "const vds=parseFloat(x.dataset.vds),vdsat=parseFloat(x.dataset.vdsat),vgs=parseFloat(x.dataset.vgs),vth=parseFloat(x.dataset.vth);"
        "const vds_eff=Math.abs(vds),vdsat_eff=Math.abs(vdsat),vgs_eff=Math.abs(vgs),vth_eff=Math.abs(vth);"
        "const ids=parseFloat(x.dataset.ids),gm=parseFloat(x.dataset.gm),gds=parseFloat(x.dataset.gds),gmoverid=Math.abs(parseFloat(x.dataset.gmoverid));"
        "const margin=vds_eff-vdsat_eff;"
        "const ratio=vdsat_eff>1e-12?(vds_eff/vdsat_eff):999;"
        "const vov=vgs_eff-vth_eff;"
        "let metric=margin,warn=false;"
        "if(rule==='vds_vdsat'){metric=margin;warn=!isNaN(metric)&&cmp(metric,op,thresh);}"
        "else if(rule==='vds_ratio'){metric=ratio;warn=!isNaN(metric)&&cmp(metric,op,thresh);}"
        "else if(rule==='vds_vov'){metric=vds_eff-vov;warn=!isNaN(metric)&&cmp(metric,op,thresh);}"
        "else if(rule==='vov'){metric=vov;warn=!isNaN(metric)&&cmp(metric,op,thresh);}"
        "else if(rule==='gmoverid'){metric=gmoverid;warn=!isNaN(metric)&&cmp(metric,op,thresh);}"
        "else if(rule==='custom'&&expr){try{const v=evalCustom(expr,{vds,vdsat,vgs,vth,vov,vds_eff,vdsat_eff,vgs_eff,vth_eff,pol,nmos,pmos,ids,gm,gds,gmoverid,region:reg,margin,ratio,thresh});"
        "if(v===null){exprErr=true;warn=false;}else if(typeof v==='boolean'){metric=margin;warn=v;}else if(typeof v==='number'&&isFinite(v)){metric=v;warn=cmp(v,op,thresh);}}catch(e){exprErr=true;warn=false;}}"
        "const st=reg!==2?'FLAG':(warn?'WARN':'OK');"
        "x.className=st==='FLAG'?'bad':(st==='WARN'?'warn':'ok');"
        "x.cells[0].textContent=st;"
        "x.cells[6].textContent=isNaN(metric)?'':metric.toExponential(4);"
        "const txt=x.dataset.text;"
        "const okMode=(mode==='all')||(mode==='issues'&&st!=='OK')||(mode==='flag'&&st==='FLAG')||(mode==='warn'&&st==='WARN');"
        "const okInc=!inc.length||inc.some(t=>txt.includes(t));"
        "const okExc=!exc.length||!exc.some(t=>txt.includes(t));"
        "const vis=okMode&&okInc&&okExc;x.style.display=vis?'':'none';"
        "if(vis){shown++;if(st==='FLAG')fCnt++;else if(st==='WARN')wCnt++;}});"
        "document.getElementById('summary').innerHTML='Showing <b>'+shown+'</b> rows | FLAG: <b>'+fCnt+'</b> | WARN: <b>'+wCnt+'</b>'+(exprErr?' | <b style=\"color:#b91c1c\">Custom [invalid expr]</b>':'')+' (SI scientific notation, |abs| rules)';}"
        "applyAll();</script>"
    )
    (out / "mos_regions.html").write_text(head, encoding="utf-8")

    c_preview = ", ".join(corners[:8]) + ("..." if len(corners) > 8 else "")
    lines = [
        "Source: %s" % source_desc,
        "Corners: %d (%s)" % (len(corners), c_preview),
        "MOS count: %d" % len(rows),
        "FLAG (region != 2): %d" % len(bad),
        "WARN (%s): %d" % (rule_desc, len(warns)),
    ]
    for r in bad[:40]:
        lines.append(
            "FLAG [%s] %s region=%s metric=%s %s model=%s ids=%s vds=%s vdsat=%s"
            % (
                r.get("corner", "nominal"),
                r.get("mos_type", "NMOS"),
                r["region"],
                fmt_sci(r.get("margin_metric")),
                r["path"],
                r["model"],
                fmt_sci(r.get("ids")),
                fmt_sci(r.get("vds")),
                fmt_sci(r.get("vdsat")),
            )
        )
    for r in warns[:40]:
        lines.append(
            "WARN [%s] %s region=%s metric=%s %s model=%s ids=%s vds=%s vdsat=%s"
            % (
                r.get("corner", "nominal"),
                r.get("mos_type", "NMOS"),
                r["region"],
                fmt_sci(r.get("margin_metric")),
                r["path"],
                r["model"],
                fmt_sci(r.get("ids")),
                fmt_sci(r.get("vds")),
                fmt_sci(r.get("vdsat")),
            )
        )
    if len(bad) > 40 or len(warns) > 40:
        lines.append("... (more FLAG/WARN rows in CSV/HTML/Virtuoso table)")
    (out / "mos_regions_summary.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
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
    ap.add_argument(
        "--margin-rule",
        default="vds_vdsat",
        help="saturation warning criterion: vds_vdsat (default), vds_vov, vov, vds_ratio, gmoverid, or custom",
    )
    ap.add_argument(
        "--margin-op",
        default="<",
        choices=["<", "<=", ">", ">="],
        help="comparison operator for numeric margin rules (default: <)",
    )
    ap.add_argument(
        "--margin-val",
        type=float,
        default=0.05,
        help="threshold value in SI units (e.g. 50e-3 = 0.05 V for Vds-Vdsat, default: 0.05)",
    )
    ap.add_argument(
        "--margin-expr",
        default="",
        help="custom numeric or boolean expression (SI Volts, variables: nmos,pmos,pol,vds,vdsat,vgs,vth,vov,ids,gm,gds,gmoverid,region,margin,ratio,thresh)",
    )
    ap.add_argument(
        "--include",
        default="",
        help="comma/space-separated whitelist substrings for hierarchy/device",
    )
    ap.add_argument(
        "--exclude",
        default="",
        help="comma/space-separated blacklist substrings for hierarchy/device (e.g. I_DIG,MN_SU)",
    )
    a = ap.parse_args()

    effective_rule = "custom" if a.margin_expr.strip() else a.margin_rule
    out = Path(a.out)
    if a.history_dir:
        hdir = Path(a.history_dir)
        sources = discover_history_dcop_files(hdir)
        if not sources:
            raise SystemExit("No psf/dcOpInfo.info or run.raw/dcOpInfo.info found under %s" % hdir)
        rdb_path = Path(a.rdb) if a.rdb else Path(str(hdir) + ".rdb")
        rows, corners, dev_types = parse_sources(
            sources,
            history_dir=hdir,
            rdb_path=rdb_path,
            margin_val=a.margin_val,
            margin_rule=effective_rule,
            margin_op=a.margin_op,
            margin_expr=a.margin_expr,
            include_spec=a.include,
            exclude_spec=a.exclude,
        )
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
            margin_val=a.margin_val,
            margin_rule=effective_rule,
            margin_op=a.margin_op,
            margin_expr=a.margin_expr,
            include_spec=a.include,
            exclude_spec=a.exclude,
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

    rows, corners, dev_types = parse_sources(
        [src],
        margin_val=a.margin_val,
        margin_rule=effective_rule,
        margin_op=a.margin_op,
        margin_expr=a.margin_expr,
        include_spec=a.include,
        exclude_spec=a.exclude,
    )
    lines = write_outputs(
        out,
        rows,
        source_desc=str(src),
        corners=corners,
        dev_types=dev_types,
        history_name=a.history_name,
        design=a.design,
        margin_val=a.margin_val,
        margin_rule=effective_rule,
        margin_op=a.margin_op,
        margin_expr=a.margin_expr,
        include_spec=a.include,
        exclude_spec=a.exclude,
    )
    print("\n".join(lines))


if __name__ == "__main__":
    main()
