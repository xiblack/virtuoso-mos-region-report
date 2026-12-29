# Spectre `dcOpInfo.info` Rawfile Format

Cadence Spectre writes DC operating-point data to `psf/dcOpInfo.info` (ADE XL / Maestro / ADE L) or `run.raw/dcOpInfo.info` (standalone Spectre).

## Binary vs ASCII PSF

- **ADE XL / Maestro** write **binary PSF (`BINPSF`)** by default.
- `scripts/report_mos_regions.py` inspects the file header for `BINPSF` or NUL bytes; when binary PSF is detected, it automatically converts the file to a temporary ASCII PSF using Cadence's `psf -i <input> -o <temp_ascii>` before parsing and cleans up the temporary file on exit.

## ASCII PSF Structure

ASCII PSF `dcOpInfo.info` contains a `TYPE` section followed by a `VALUE` section. Any `STRUCT` definition in `TYPE` whose member list includes `region`, `vgs`, `vds`, and `ids` (e.g., `bsim3v3`, `bsim4`, `psp103`, `bsimcmg`, etc.) is dynamically recognized as a MOS operating-point type.

Each record in `VALUE` has the form:

```text
"I_DUT.I_EA.M6" "bsim3v3" (
  <one numeric value per TYPE property>
) PROP(
  "model" "n33"
)
```

The parser maps property names by position from the `TYPE` section rather than hardcoding offsets, extracting `ids`, `vgs`, `vds`, `vbs`, `vth`, `vdsat`, `gm`, `gds`, `gmoverid`, and `region` while preserving the full hierarchy path.

## ADE XL / Maestro Multi-Corner `.rdb` Resolution

When invoked with `--history-dir <dir> --rdb <file>`, the parser:
1. Recursively discovers all `**/psf/dcOpInfo.info` and `**/run.raw/dcOpInfo.info` under `<dir>`.
2. Opens `<file>` as a SQLite database and joins `point(pointID, cornerID)` with `corner(cornerID, name)` (mapping empty string `""` to `"Nominal"`) so each simulation point directory (`1/`, `2/`, `3/`, ...) is labeled with its exact ADE XL / Maestro corner name.
