---
name: virtuoso-mos-region-report
description: Parse Cadence Spectre / ADE XL / Maestro / ADE L DC operating-point results (ASCII or binary PSF, multi-corner with .rdb corner mapping) and inspect MOS operating regions (region != 2 flagged) via either a CIW-only load script or a full Virtuoso UI button edition with adaptive responsive table and cross-hierarchy schematic highlighting.
---

# Virtuoso MOS Region Report

Use this skill when inspecting MOS operating regions (`region`, `ids`, `vgs`, `vds`, `vbs`, `vth`, `vdsat`, `gm`, `gds`, `gm/id`) after a Cadence Virtuoso / Spectre DC simulation.

This skill provides **two independent SKILL editions** sharing the exact same Python parser backend (`scripts/report_mos_regions.py`):

| Edition | SKILL File | Best For | UI Hooks / Timers |
| --- | --- | --- | --- |
| **CIW Edition (CIW 轻量版)** | `versions/ciw/virtuoso_mos_region_report_ciw.il` | Controlled PDK/company environments, zero UI footprint, on-demand CIW invocation | None (no toolbars, no `hiRegTimer` poller, no `axlGetDataViewHistoryUserMenu` override) |
| **UI Button Edition (UI 按钮版)** | `versions/ui/virtuoso_mos_region_report_ui.il` | Daily interactive analog design & PVT corner verification with one-click buttons | Per-window `MOS` toolbars (Maestro / ADE XL / ADE L / Schematic) + History right-click menu + 2s auto-attach timer |

For the complete Chinese feature specification and user manual, read [MANUAL.md](MANUAL.md).

## Quick Start

### Option 1: CIW-Only Edition (仅 CIW `load`)

```lisp
load("<skill_dir>/versions/ciw/virtuoso_mos_region_report_ciw.il")
VBRMOSRegionReportOpen()
```

Key CIW commands:
- `VBRMOSRegionReportOpen()` — auto-connect to the active ADE XL / Maestro / ADE L session (or restore minimized report window).
- `VBRMOSRegionReportFromADE()` / `VBRMOSRegionReportFromADE(sess histName)` — parse selected/specified ADE XL or Maestro history across all corners (reads `.rdb` for exact corner names).
- `VBRMOSRegionReportFromADEL(asiSess)` — parse an open ADE L session's `psf/dcOpInfo.info`.
- `VBRMOSRegionReport(dcopInfo outDir)` — parse a single `dcOpInfo.info` (ASCII or binary PSF).
- `VBRMOSRegionReportFromRun(runDir outDir)` — parse `<runDir>/run.raw/dcOpInfo.info`.
- `VBRMOSRegionReportAuto(runRoot outDir)` — find and parse the newest `dcOpInfo.info` under `runRoot`.
- `VBRMOSRegionReportShowTable(outDir)` — open the adaptive report table for an existing `<outDir>/mos_regions.csv`.
- `VBRMOSRegionReportOpenPath("I_DUT.I_EA.M6")` — jump to the containing schematic and highlight the MOS instance.
- `VBRMOSRegionReportHelp()` — print the CIW command cheat-sheet.

### Option 2: UI Button Edition (UI 按钮集成版)

```lisp
load("<skill_dir>/versions/ui/virtuoso_mos_region_report_ui.il")
```

After loading (or adding to `~/.cdsinit`), all entry points work with one click:
1. **Maestro / ADE XL toolbar `MOS` button** — loads the window's currently selected or latest simulation history.
2. **ADE XL / Maestro Data View -> History right-click menu** (`MOS DC Region Report`) — loads the right-clicked history directly.
3. **Schematic (top & sub-block) toolbar `MOS` button** — matches the open ADE XL / Maestro / ADE L session for the design and loads/refreshes its latest DC results.
4. **ADE L / Test Editor toolbar `MOS` button** — loads the ADE L session's latest `psf/dcOpInfo.info`.
5. **Report window top bar** — switch histories via the `ADE History` dropdown or click `Load ADE/Maestro History`.

## Shared Capabilities

- **Binary & ASCII PSF support**: automatically detects binary PSF (`BINPSF`) from ADE XL / Maestro and converts transparently via Cadence `psf -i <in> -o <out>`.
- **Multi-corner `.rdb` resolution**: discovers all `**/psf/dcOpInfo.info` and `**/run.raw/dcOpInfo.info` under a history directory and maps `pointID` -> exact corner name (`Nominal`, `FF_27`, `SS_27`, etc.) from `.rdb` SQLite metadata.
- **Adaptive responsive report window**: built on IC617 `hiCreateLayoutForm` box layouts; all buttons, filters, and the 12-column sortable table dynamically adapt to window size and screen resolution (`hiGetMaxScreenCoords()`).
- **Single-window live filtering**: filter by `Corner`, `Status` (`All`/`FLAG`/`OK`), `Model`, `Region`, `Device` substring, plus `Only FLAG (region != 2)` and `Show All`.
- **Cross-hierarchy schematic highlight**: opens the deepest containing schematic from the active testbench, handles case-insensitive instance names and flattened subblocks, and selects the MOS device.
- **Signal-safe execution & FUSE protection**: uses `ipcBeginProcess`/`ipcWait` (immune to Virtuoso `SIGALRM`/`SIGCHLD` interrupting `system()` with `-1`) and prefers a local Linux mirror (`~/.vbr_mos_region_report/scripts/report_mos_regions.py`) when available.

## Region Interpretation

Preserve Spectre's exact integer `region` value (`0`=cutoff, `1`=triode/linear, `2`=saturation, `3`=subthreshold, `4`=breakdown, depending on model). `region == 2` is marked `OK` and all other values are marked `FLAG` for review. A flagged device is not automatically a bug (e.g., startup switches or pass transistors under dropout may intentionally leave saturation).

## Spectre Capture Requirement

Ensure DC operating points are saved in the simulation:

```spectre
dcOp dc
dcOpInfo info what=oppoint where=rawfile
saveOptions options save=allpub currents=all
```

## Outputs

Running the parser creates:
- `mos_regions.csv` — flat CSV with Corner, Hierarchy, Model, Region, and DC operating-point columns;
- `mos_regions.json` — structured metadata and device records;
- `mos_regions.html` — standalone browser report with `region != 2` pre-filtered;
- `mos_regions_summary.txt` — concise summary text.

For rawfile format details, see [references/dcoppoint-format.md](references/dcoppoint-format.md).
