# Virtuoso MOS Region Report (`virtuoso-mos-region-report`)

面向 **Cadence Virtuoso（IC 6.1.7+）+ Spectre** 的 MOS 管 DC 工作区一键检查工具，提供 **CIW 轻量版** 与 **UI 按钮集成版** 两个独立版本，共用同一套 Python 解析后端与响应式自适应窗口。

![Cover](docs_images/01_cover.png)

---

## 核心特性

- **双版本按需选择**：
  - **CIW 轻量版**（`versions/ciw/virtuoso_mos_region_report_ciw.il`）：仅在 CIW 中 `load`，**零工具栏改动、不覆盖右键菜单、无后台定时器**。
  - **UI 按钮集成版**（`versions/ui/virtuoso_mos_region_report_ui.il`）：自动在 **Maestro / ADE XL / ADE L / Schematic（含子电路）** 挂载独立 `MOS` 工具栏按钮，并注册 **Data View -> History** 右键菜单 `MOS DC Region Report`。
- **二进制 & ASCII PSF 自动兼容**：自动识别 ADE XL / Maestro 默认输出的二进制 PSF（`BINPSF`）并调用 Cadence `psf` 转换解析，完整兼容 `psf` 末尾小数点浮点格式（如 `143068.`）、`NaN`、`Inf`。
- **多 Corner 自动聚合与 `.rdb` 映射**：扫描历史目录下全部 `psf/dcOpInfo.info` 与 `run.raw/dcOpInfo.info`，读取 `.rdb` SQLite 精准还原 `Nominal`、`FF_27`、`SS_27` 等 Corner 名称，兼容只读运行历史（如 `*.RO`）。
- **自适应响应式窗口（15 列统一 SI 科学计数法）**：基于 IC617 `hiCreateLayoutForm` 弹性盒布局，自动适配当前屏幕分辨率，展示 `Status / Corner / Hierarchy / Model / Type(NMOS/PMOS) / Region / Margin(V) / Ids / Vgs / Vds / Vth / Vdsat / Gm / Gds / Gm/Id`，所有按钮、多维筛选栏与表格随拖拉缩放同步自适应。
- **可自定义饱和裕量预警（区分 NMOS/PMOS 正负号）**：除硬性 `FLAG (region != 2)` 外，支持对 `region == 2` 器件进行 `WARN` 裕量预警。严格区分 NMOS (`+`) 与 PMOS (`-`) 电压符号（NMOS `Vds - Vdsat`，PMOS `Vdsat - Vds`），内置 5 种常用签核预设（`Vds-Vdsat(V)[N+/P-]`、`Vds-Vov(V)[N+/P-]`、`Vgs-Vth(V)[N+/P-]`、`Vds/Vdsat[N+/P-]`、`gm/Id(1/V)`）、可调比较符（`<`/`<=`/`>`/`>=`）与阈值（默认 `5.000e-02` V），并支持 **`Custom` 自定义判断语句**（例如 `(nmos && vds - vdsat < 200e-3) || (pmos && vdsat - vds < 800e-3)` 或 `|vdsat|`），实时毫秒级重算无需重跑解析。
- **模块白名单 / 黑名单过滤（`Include` / `Exclude`）**：支持逗号/分号/空格分隔多关键字（大小写不敏感），可一键屏蔽启动管、数字模块、开关管等预期非饱和器件（如 `Exclude: I_DIG, MN_SU, MN_PULL`），配合 `FLAG + WARN` 快捷按钮精准聚焦真实隐患。
- **内置 Help 菜单栏与帮助文档窗口**：报告窗口顶部内置 `Help` 菜单栏（`Quick Guide` / `WARN Rules (N+/P-)` / `Custom Expr` / `Filters & CIW API`），点击一键弹出可缩放帮助窗口查看完整使用指导、NMOS/PMOS 符号约定、自定义表达式变量与示例及 CIW/CLI 命令速查；ADE History 右键菜单与独立 HTML 报告同步提供 Help 入口。
- **跨层级原理图一键高亮**：选中表格任意器件点击 `Open / Highlight selected`，自动逐级下钻打开最深层子原理图并高亮选中目标 MOS 管（兼容大小写与子模块展平兜底）。
- **信号安全与防缓存异常**：底层采用 `ipcBeginProcess + ipcWait` 替代 `system()`，避免 Virtuoso 定时器信号中断返回 `-1`；支持容器本地路径 `~/.vbr_mos_region_report/` 免疫共享挂载 FUSE 缓存异常。

![Real Virtuoso v1.1.0 Custom Margin Warning and Include/Exclude](docs_images/real_07_margin_warn_exclude.png)

![Real Virtuoso Built-in Help Guide](docs_images/real_08_help_guide.png)

![Real Virtuoso Adaptive MOS Report](docs_images/real_03_report_table_all.png)

![Real Virtuoso Schematic Highlight](docs_images/real_05_schematic_highlight.png)

---

## 快速开始

### 1. 准备解析后端（Python 3.6+ 标准库，无第三方依赖）

```bash
mkdir -p ~/.vbr_mos_region_report/scripts
/bin/cp -f scripts/report_mos_regions.py ~/.vbr_mos_region_report/scripts/
/bin/cp -f scripts/watch_dc_report.py ~/.vbr_mos_region_report/scripts/
/bin/cp -f assets/mos_region.xpm ~/.vbr_mos_region_report/mos_region.xpm
```

### 2. 版本一：CIW 轻量版（零 UI 侵入）

```lisp
load("/path/to/versions/ciw/virtuoso_mos_region_report_ciw.il")
VBRMOSRegionReportOpen()
```

### 3. 版本二：UI 按钮集成版（一键直达）

```lisp
load("/path/to/versions/ui/virtuoso_mos_region_report_ui.il")
```

可将该行写入 `~/.cdsinit` 实现启动 Virtuoso 自动挂载按钮与右键菜单。

### 4. 独立命令行解析（无需打开 Virtuoso）

```bash
# 解析单个 dcOpInfo.info
python3 scripts/report_mos_regions.py /path/to/psf/dcOpInfo.info -o /tmp/mos_report

# 解析多 Corner ADE XL / Maestro 历史目录（含自定义 NMOS/PMOS 裕量规则与黑名单过滤）
python3 scripts/report_mos_regions.py \
  --history-dir /path/to/results/maestro/Interactive.0 \
  --rdb /path/to/results/maestro/Interactive.0.rdb \
  --history-name Interactive.0 \
  --design lib/cell/maestro \
  --exclude "I_DIG,MN_SU,MN_PULL" \
  --margin-expr "(nmos && vds - vdsat < 200e-3) || (pmos && vdsat - vds < 800e-3)" \
  -o /tmp/mos_report
```

---

## 文档导航

- 完整中文功能说明与使用指导手册：[MANUAL.md](MANUAL.md)
- Agent Skill 入口定义：[SKILL.md](SKILL.md)
- B 站图文介绍稿件：[bilibili_guide.md](bilibili_guide.md)
- Spectre PSF / `dcOpInfo.info` 解析格式说明：[references/dcoppoint-format.md](references/dcoppoint-format.md)

## 目录结构

```text
virtuoso-mos-region-report/
├── README.md
├── SKILL.md
├── MANUAL.md
├── bilibili_guide.md
├── LICENSE
├── versions/
│   ├── ciw/virtuoso_mos_region_report_ciw.il  # 版本一：CIW 轻量版
│   └── ui/virtuoso_mos_region_report_ui.il    # 版本二：UI 按钮集成版
├── scripts/
│   ├── report_mos_regions.py                  # 核心解析引擎（Python 3.6+）
│   └── watch_dc_report.py                     # 可选：DC 仿真完成自动监听
├── assets/
│   └── mos_region.xpm                         # 16x16 工具栏图标
├── docs_images/                               # 配套高清说明配图
└── references/
    └── dcoppoint-format.md                    # PSF 格式参考
```

## License

MIT License. See [LICENSE](LICENSE).
