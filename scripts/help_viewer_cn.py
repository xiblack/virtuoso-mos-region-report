#!/usr/bin/env python3
"""Standalone UTF-8 Chinese/English Help Viewer for virtuoso-mos-region-report.

Why a dedicated GTK3/Pango helper process?
Cadence Virtuoso IC 6.1.7 often runs under LC_ALL=C / POSIX locale (which
turns raw UTF-8 strings in hiCreateMLTextField into Latin-1 mojibake) and
caches its Qt4 font database at startup. Launching this lightweight GTK3
viewer reads HELP_CN.md in UTF-8 via Pango/Fontconfig so Chinese text and
copyable Custom Expr examples always render cleanly without restarting
Virtuoso. Falls back cleanly to zenity if GTK3 is unavailable.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

TOPIC_META = [
    ("guide", "1. 快速上手 (Quick Guide)"),
    ("warn", "2. 饱和裕量规则 (WARN Rules)"),
    ("expr", "3. 表达式与关键字 (Custom Expr)"),
    ("filter", "4. 筛选与命令 (Filters & API)"),
]

EN_SECTIONS = {
    "guide": (
        "=== 1. Quick Start & Overview (Virtuoso MOS DC Region Report v1.1) ===\n\n"
        "Purpose:\n"
        "  Read-only DC operating-point checker for Cadence Virtuoso + Spectre.\n"
        "  Parses single runs or multi-corner ADE XL / Maestro histories (binary BINPSF & ASCII).\n\n"
        "Spectre Prerequisite:\n"
        "  Enable 'Save DC Operating Point' (dcOpInfo info what=oppoint where=rawfile).\n\n"
        "UI Entry Points:\n"
        "  1. Maestro / ADE XL toolbar 'MOS' button -> loads selected/latest history\n"
        "  2. Data View -> History right-click      -> 'MOS DC Region Report'\n"
        "  3. Schematic toolbar 'MOS' button        -> matches active ADE session\n"
        "  4. ADE L / Test Editor 'MOS' button      -> loads latest psf/dcOpInfo.info\n"
        "  5. Report window top bar                 -> switch ADE History & reload\n\n"
        "Spectre MOS Region Codes:\n"
        "  0 = Cutoff -> FLAG    1 = Triode -> FLAG    2 = Saturation -> OK / WARN\n"
        "  3 = Subthreshold -> FLAG    4 = Breakdown -> FLAG\n"
    ),
    "warn": (
        "=== 2. Saturation Margin Warning Rules (Unified Absolute-Value Screening) ===\n\n"
        "Spectre outputs positive Vds/Vdsat/Vgs/Vth for NMOS and negative values for PMOS.\n"
        "All built-in WARN rules take absolute values (|Vds|, |Vdsat|, |Vgs|, |Vth|)\n"
        "so NMOS and PMOS are screened uniformly under one rule (table preserves raw signs).\n\n"
        "Built-in WARN Rules (SI scientific notation, Volts):\n"
        "  1. |Vds|-|Vdsat|(V)  (default < 5.000e-02) : abs(vds) - abs(vdsat)\n"
        "  2. |Vds|-|Vov|(V)    (default < 5.000e-02) : abs(vds) - (abs(vgs) - abs(vth))\n"
        "  3. |Vgs|-|Vth|(V)    (default < 5.000e-02) : abs(vgs) - abs(vth)\n"
        "  4. |Vds|/|Vdsat|     (default < 1.200e+00) : abs(vds) / abs(vdsat)\n"
        "  5. gm/Id(1/V)        (default > 2.000e+01) : abs(gmoverid)\n"
        "  6. Custom            (user-defined expression in 'Custom Expr')\n"
    ),
    "expr": (
        "=== 3. Custom Expression Syntax & Keywords (Custom Expr) ===\n\n"
        "All voltages are in SI Volts (50mV = 0.05 or 50e-3).\n\n"
        "Keywords (case-insensitive):\n"
        "  Raw signed Spectre values (wrap with |...| or abs()):\n"
        "    vds, vdsat, vgs, vth, ids (alias: id)\n"
        "  Precomputed absolute / unified quantities (positive for both NMOS & PMOS):\n"
        "    vds_eff = |vds|, vdsat_eff = |vdsat|, vgs_eff = |vgs|, vth_eff = |vth|\n"
        "    margin  = |vds| - |vdsat|, ratio = |vds| / |vdsat|, vov = |vgs| - |vth|\n"
        "  Small-signal & other:\n"
        "    gm, gds, gmoverid (|gm/Id|), region, thresh\n\n"
        "Operators & Functions:\n"
        "  + - * / ** |x| abs(x) min(a,b) max(a,b) sqrt(x) < <= > >= == != &&/and ||/or !/not\n\n"
        "Examples:\n"
        "  Numeric (compared with Op + Thresh): |vds| - 1.2*|vdsat|   |vdsat|   gm / gds\n"
        "  Boolean (triggers WARN directly)   : |vds| - |vdsat| < 0.2 || |vds|/|vdsat| < 2.2\n"
    ),
    "filter": (
        "=== 4. Include / Exclude Filters & CIW / CLI Reference ===\n\n"
        "Include (Whitelist) / Exclude (Blacklist):\n"
        "  Comma, semicolon, or space-separated case-insensitive substrings.\n"
        "  Example Exclude: I_DIG, MN_SU, MN_PULL\n\n"
        "CIW Commands:\n"
        "  VBRMOSRegionReportOpen()\n"
        "  VBRMOSRegionReportFromADE()\n"
        "  VBRMOSRegionSetMarginRule(\"|Vds|-|Vdsat|(V)\" \"<\" 0.1)\n"
        "  VBRMOSRegionSetMarginRule(\"Custom\" \"<\" 0.05 \"|vds| - 1.2*|vdsat|\")\n"
        "  VBRMOSRegionReportShowHelp(\"expr\")\n"
    ),
}


def load_cn_sections(help_path):
    sections = {}
    if not help_path or not Path(help_path).is_file():
        return sections
    text = Path(help_path).read_text(encoding="utf-8", errors="replace")
    cur = None
    buf = []
    for line in text.splitlines():
        m = re.search(r"<!--\s*TOPIC:([a-zA-Z0-9_]+)\s*-->", line)
        if m:
            if cur:
                sections[cur] = "\n".join(buf).strip() + "\n"
            cur = m.group(1)
            buf = []
        elif cur is not None:
            buf.append(line)
    if cur:
        sections[cur] = "\n".join(buf).strip() + "\n"
    return sections


def run_gtk(sections_zh, initial_topic="guide", initial_lang="zh"):
    import gi

    gi.require_version("Gtk", "3.0")
    from gi.repository import Gtk, Pango

    win = Gtk.Window(title="Virtuoso MOS 工作区检查工具 - 使用说明与表达式指南")
    win.set_default_size(860, 650)
    win.set_border_width(8)
    win.connect("destroy", Gtk.main_quit)

    vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
    win.add(vbox)

    # Top bar: language toggle + copyable quick tip
    topbar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    hint = Gtk.Label(
        label="提示：所有表达式示例均支持直接选中复制（Ctrl+C）到 Virtuoso 的 Custom Expr 输入框。"
    )
    hint.set_xalign(0.0)
    lang_btn = Gtk.Button(label="切换英文 (EN)" if initial_lang == "zh" else "切换中文 (CN)")
    topbar.pack_start(hint, True, True, 0)
    topbar.pack_end(lang_btn, False, False, 0)
    vbox.pack_start(topbar, False, False, 0)

    notebook = Gtk.Notebook()
    vbox.pack_start(notebook, True, True, 0)

    state = {"lang": initial_lang}
    buffers = {}

    font_desc = Pango.FontDescription("Monospace 10")
    for idx, (key, title) in enumerate(TOPIC_META):
        scrolled = Gtk.ScrolledWindow()
        scrolled.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)
        scrolled.set_shadow_type(Gtk.ShadowType.IN)
        tv = Gtk.TextView()
        tv.set_editable(False)
        tv.set_cursor_visible(True)
        tv.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        tv.set_left_margin(12)
        tv.set_right_margin(12)
        tv.set_top_margin(10)
        tv.set_bottom_margin(10)
        try:
            tv.override_font(font_desc)
        except Exception:
            pass
        buf = tv.get_buffer()
        buffers[key] = buf
        scrolled.add(tv)
        notebook.append_page(scrolled, Gtk.Label(label=title))

    def refresh_text():
        is_zh = state["lang"] == "zh"
        for key, _ in TOPIC_META:
            content = (
                sections_zh.get(key) or EN_SECTIONS.get(key, "")
                if is_zh
                else EN_SECTIONS.get(key, "")
            )
            buffers[key].set_text(content)
        lang_btn.set_label("切换英文 (EN)" if is_zh else "切换中文 (CN)")

    def on_toggle(_btn):
        state["lang"] = "en" if state["lang"] == "zh" else "zh"
        refresh_text()

    lang_btn.connect("clicked", on_toggle)
    refresh_text()

    # Bottom bar with Close button
    botbar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    close_btn = Gtk.Button(label="关闭 (Close)")
    close_btn.connect("clicked", lambda _b: win.destroy())
    botbar.pack_end(close_btn, False, False, 0)
    vbox.pack_start(botbar, False, False, 0)

    win.show_all()
    topic_keys = [k for k, _ in TOPIC_META]
    if initial_topic in topic_keys:
        notebook.set_current_page(topic_keys.index(initial_topic))
    Gtk.main()


def clean_cadence_env_if_needed():
    """Strip Cadence-bundled library paths that often break system GTK3/Qt/Tk
    when launched from inside Virtuoso on RHEL/CentOS EDA servers, then
    re-exec once with the cleaned environment."""
    if os.environ.get("VBR_HELP_CLEAN_ENV") == "1":
        return
    cadence_markers = (
        "cadence", "ic6", "ic23", "tools.lnx86", "dfii", "/oa_", "mmsim", "spectre"
    )
    need_reexec = False
    new_env = dict(os.environ)

    ld = new_env.get("LD_LIBRARY_PATH", "")
    if ld:
        parts = [p for p in ld.split(":") if p]
        kept = [p for p in parts if not any(m in p.lower() for m in cadence_markers)]
        if len(kept) != len(parts):
            need_reexec = True
            if kept:
                new_env["LD_LIBRARY_PATH"] = ":".join(kept)
            else:
                new_env.pop("LD_LIBRARY_PATH", None)

    for var in ("QT_PLUGIN_PATH", "QT_QPA_PLATFORM_PLUGIN_PATH", "TCL_LIBRARY", "TK_LIBRARY"):
        val = new_env.get(var, "")
        if val and any(m in val.lower() for m in cadence_markers):
            new_env.pop(var, None)
            need_reexec = True

    if new_env.get("LC_ALL") in ("C", "POSIX"):
        new_env.pop("LC_ALL", None)
    new_env.setdefault("LANG", "en_US.UTF-8")

    if need_reexec:
        new_env["VBR_HELP_CLEAN_ENV"] = "1"
        try:
            os.execve(sys.executable, [sys.executable] + sys.argv, new_env)
        except Exception:
            pass


def run_qt(sections_zh, initial_topic="guide", initial_lang="zh"):
    qt_mod = None
    for mod in ("PyQt5", "PySide2", "PyQt6", "PySide6"):
        try:
            widgets = __import__(mod + ".QtWidgets", fromlist=["QApplication"])
            gui = __import__(mod + ".QtGui", fromlist=["QFont"])
            qt_mod = (mod, widgets, gui)
            break
        except Exception:
            continue
    if qt_mod is None:
        raise RuntimeError("No Qt Python bindings available")

    _, QtWidgets, QtGui = qt_mod
    app = QtWidgets.QApplication.instance() or QtWidgets.QApplication(sys.argv[:1])
    win = QtWidgets.QWidget()
    win.setWindowTitle("Virtuoso MOS 工作区检查工具 - 使用说明与表达式指南 (Help)")
    win.resize(900, 680)

    layout = QtWidgets.QVBoxLayout(win)
    topbar = QtWidgets.QHBoxLayout()
    hdr = QtWidgets.QLabel("<b>Virtuoso MOS DC Region Report — 中文使用说明与自定义表达式速查</b>")
    topbar.addWidget(hdr)
    topbar.addStretch(1)
    lang_btn = QtWidgets.QPushButton()
    topbar.addWidget(lang_btn)
    layout.addLayout(topbar)

    tabs = QtWidgets.QTabWidget()
    layout.addWidget(tabs, 1)

    font = QtGui.QFont("Monospace", 10)
    editors = {}
    for key, title in TOPIC_META:
        ed = QtWidgets.QPlainTextEdit()
        ed.setReadOnly(True)
        ed.setFont(font)
        editors[key] = ed
        tabs.addTab(ed, title)

    state = {"lang": initial_lang}

    def refresh():
        is_zh = state["lang"] == "zh"
        for key, _ in TOPIC_META:
            content = (
                sections_zh.get(key) or EN_SECTIONS.get(key, "")
                if is_zh
                else EN_SECTIONS.get(key, "")
            )
            editors[key].setPlainText(content)
        lang_btn.setText("切换英文 (EN)" if is_zh else "切换中文 (CN)")

    def on_toggle():
        state["lang"] = "en" if state["lang"] == "zh" else "zh"
        refresh()

    lang_btn.clicked.connect(on_toggle)
    refresh()

    botbar = QtWidgets.QHBoxLayout()
    botbar.addStretch(1)
    close_btn = QtWidgets.QPushButton("关闭 (Close)")
    close_btn.clicked.connect(win.close)
    botbar.addWidget(close_btn)
    layout.addLayout(botbar)

    topic_keys = [k for k, _ in TOPIC_META]
    if initial_topic in topic_keys:
        tabs.setCurrentIndex(topic_keys.index(initial_topic))

    win.show()
    if hasattr(app, "exec"):
        app.exec()
    else:
        app.exec_()


def run_tk(sections_zh, initial_topic="guide", initial_lang="zh"):
    import tkinter as tk
    from tkinter import ttk

    root = tk.Tk()
    root.title("Virtuoso MOS 工作区检查工具 - 使用说明与表达式指南 (Help)")
    root.geometry("900x680")
    root.minsize(640, 440)

    state = {"lang": initial_lang}
    top = ttk.Frame(root, padding=(10, 8, 10, 4))
    top.pack(fill="x")
    ttk.Label(
        top,
        text="Virtuoso MOS DC Region Report — 中文使用说明与自定义表达式速查",
    ).pack(side="left")
    lang_btn = ttk.Button(top, text="")
    lang_btn.pack(side="right")

    nb = ttk.Notebook(root)
    nb.pack(fill="both", expand=True, padx=10, pady=4)

    widgets = {}
    for key, title in TOPIC_META:
        frame = ttk.Frame(nb)
        sb_y = ttk.Scrollbar(frame, orient="vertical")
        sb_x = ttk.Scrollbar(frame, orient="horizontal")
        txt = tk.Text(
            frame,
            wrap="word",
            yscrollcommand=sb_y.set,
            xscrollcommand=sb_x.set,
            padx=10,
            pady=8,
            font=("TkFixedFont", 10),
        )
        sb_y.config(command=txt.yview)
        sb_x.config(command=txt.xview)
        sb_y.pack(side="right", fill="y")
        sb_x.pack(side="bottom", fill="x")
        txt.pack(side="left", fill="both", expand=True)
        nb.add(frame, text=title)
        widgets[key] = txt

    def refresh():
        is_zh = state["lang"] == "zh"
        for key, _ in TOPIC_META:
            content = (
                sections_zh.get(key) or EN_SECTIONS.get(key, "")
                if is_zh
                else EN_SECTIONS.get(key, "")
            )
            w = widgets[key]
            w.configure(state="normal")
            w.delete("1.0", "end")
            w.insert("1.0", content)
            w.configure(state="disabled")
        lang_btn.configure(text="切换英文 (EN)" if is_zh else "切换中文 (CN)")

    def on_toggle():
        state["lang"] = "en" if state["lang"] == "zh" else "zh"
        refresh()

    lang_btn.configure(command=on_toggle)
    refresh()

    bot = ttk.Frame(root, padding=(10, 4, 10, 8))
    bot.pack(fill="x")
    ttk.Button(bot, text="关闭 (Close)", command=root.destroy).pack(side="right")

    topic_keys = [k for k, _ in TOPIC_META]
    if initial_topic in topic_keys:
        nb.select(topic_keys.index(initial_topic))

    root.mainloop()


def run_zenity(help_path):
    z = shutil.which("zenity")
    if not z or not help_path:
        return False
    try:
        proc = subprocess.Popen(
            [
                z,
                "--text-info",
                "--title=Virtuoso MOS 工作区检查工具 - 中文使用说明",
                "--width=860",
                "--height=640",
                "--filename=%s" % help_path,
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        return False
    # Verify zenity actually stayed alive (did not immediately crash on DISPLAY/GTK)
    time.sleep(0.35)
    rc = proc.poll()
    return rc is None or rc == 0


def main():
    clean_cadence_env_if_needed()

    ap = argparse.ArgumentParser(description="Show Chinese/English Help Guide for virtuoso-mos-region-report.")
    ap.add_argument(
        "--help-file",
        default=str(Path(__file__).resolve().parents[1] / "HELP_CN.md"),
        help="Path to HELP_CN.md (defaults to ../HELP_CN.md relative to this script)",
    )
    ap.add_argument("--topic", default="guide", choices=["guide", "warn", "expr", "filter"])
    ap.add_argument("--lang", default="zh", choices=["zh", "en"])
    ap.add_argument("--backend", default="auto", choices=["auto", "gtk", "qt", "tk", "zenity", "none"])
    a = ap.parse_args()

    # Ensure UTF-8 locale inside this child process even if Virtuoso has LC_ALL=C
    if os.environ.get("LC_ALL") in ("C", "POSIX"):
        os.environ.pop("LC_ALL", None)
    os.environ.setdefault("LANG", "en_US.UTF-8")

    sections_zh = load_cn_sections(a.help_file)
    if a.backend == "none":
        sys.stderr.write("help_viewer_cn: forced none backend\n")
        sys.exit(1)

    order = (
        ["gtk", "qt", "tk", "zenity"]
        if a.backend == "auto"
        else [a.backend]
    )
    errors = []
    for backend in order:
        try:
            if backend == "gtk":
                run_gtk(sections_zh, initial_topic=a.topic, initial_lang=a.lang)
                return
            if backend == "qt":
                run_qt(sections_zh, initial_topic=a.topic, initial_lang=a.lang)
                return
            if backend == "tk":
                run_tk(sections_zh, initial_topic=a.topic, initial_lang=a.lang)
                return
            if backend == "zenity":
                if run_zenity(a.help_file):
                    return
                errors.append("zenity: unavailable or exited immediately")
        except Exception as exc:
            errors.append("%s: %s" % (backend, exc))

    sys.stderr.write("help_viewer_cn: no GUI backend succeeded (%s)\n" % "; ".join(errors))
    sys.exit(1)


if __name__ == "__main__":
    main()
