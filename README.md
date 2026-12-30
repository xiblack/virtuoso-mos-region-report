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
- **可自定义饱和裕量预警（统一绝对值筛选 + 科学计数法）**：除硬性 `FLAG (region != 2)` 外，支持对 `region == 2` 器件进行 `WARN` 裕量预警。`WARN Rule` 不区分 PMOS/NMOS，针对 PMOS（负值）与 NMOS（正值）的属性正负号统一取绝对值筛选（表格本身保留 Spectre 原始正负号）。内置 5 种常用签核预设（`|Vds|-|Vdsat|(V)`、`|Vds|-|Vov|(V)`、`|Vgs|-|Vth|(V)`、`|Vds|/|Vdsat|`、`gm/Id(1/V)`）、可调比较符（`<`/`<=`/`>`/`>=`）与 SI 阈值（默认 `5.000e-02` V），并支持 **`Custom` 自定义判断表达式**（例如 `|vds| - 1.2*|vdsat|`、`|vdsat|`、`|vds| - |vdsat| < 0.2 || |vds|/|vdsat| < 1.5`），实时毫秒级重算无需重跑解析。
- **模块白名单 / 黑名单过滤（`Include` / `Exclude`）**：支持逗号/分号/空格分隔多关键字（大小写不敏感），可一键屏蔽启动管、数字模块、开关管等预期非饱和器件（如 `Exclude: I_DIG, MN_SU, MN_PULL`），配合 `FLAG + WARN` 快捷按钮精准聚焦真实隐患。
- **内置 `Help` 菜单栏与中英双语帮助文档（`HELP_CN.md`）**：报告窗口顶部内置 `Help` 菜单栏（`Quick Guide` / `WARN Rules` / `Custom Expr` / `Filters & CIW API`），默认读取 [HELP_CN.md](HELP_CN.md) 展示中文使用说明、表达式写法与全关键字速查表，并支持一键 `Lang: CN / EN` 切换；ADE History 右键菜单与独立 HTML 报告同步内置中文帮助。
- **跨层级原理图一键高亮**：选中表格任意器件点击 `Open / Highlight selected`，自动逐级下钻打开最深层子原理图并高亮选中目标 MOS 管（兼容大小写与子模块展平兜底）。
- **信号安全与防缓存异常**：底层采用 `ipcBeginProcess + ipcWait` 替代 `system()`，避免 Virtuoso 定时器信号中断返回 `-1`；支持容器本地路径 `~/.vbr_mos_region_report/` 免疫共享挂载 FUSE 缓存异常。

![Real Virtuoso v1.1.2 Built-in Absolute-Value WARN Rule](docs_images/real_09_builtin_warn_rule.png)

![Real Virtuoso v1.1.2 Include/Exclude Subblock Filter](docs_images/real_10_include_exclude_filter.png)

![Real Virtuoso v1.1.2 Custom Expr Margin Warning and Exclude](docs_images/real_07_margin_warn_exclude.png)

![Real Virtuoso Built-in GTK3 Chinese Help Guide](docs_images/real_08_help_guide.png)

![Real Virtuoso Adaptive MOS Report](docs_images/real_03_report_table_all.png)

![Real Virtuoso Schematic Highlight](docs_images/real_05_schematic_highlight.png)

---

## 快速开始

### 1. 部署到本机或公司 Linux EDA 服务器（免 root，仅依赖 Python 3.6+ 标准库）

**方式 A：个人部署（最省事，无需环境变量）**
```bash
mkdir -p ~/.vbr_mos_region_report
cp -rf /path/to/virtuoso-mos-region-report/* ~/.vbr_mos_region_report/
```

**方式 B：公司团队共享部署（放到公共只读目录，如 `/proj/eda/tools/virtuoso-mos-region-report`）**
```bash
# bash / zsh（放在团队启动环境脚本中）
export VBR_MOS_REGION_SKILL_DIR=/proj/eda/tools/virtuoso-mos-region-report

# csh / tcsh
setenv VBR_MOS_REGION_SKILL_DIR /proj/eda/tools/virtuoso-mos-region-report
```
> 离线内网服务器可先在有网环境下载 Release 压缩包，传到服务器解压即可；启动 Virtuoso 的 shell 需保证 `which python3`（3.6+）与 `which psf`（Cadence 自带）可用。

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

# 解析多 Corner ADE XL / Maestro 历史目录（含自定义绝对值裕量规则与黑名单过滤）
python3 scripts/report_mos_regions.py \
  --history-dir /path/to/results/maestro/Interactive.0 \
  --rdb /path/to/results/maestro/Interactive.0.rdb \
  --history-name Interactive.0 \
  --design lib/cell/maestro \
  --exclude "I_DIG,MN_SU,MN_PULL" \
  --margin-expr "|vds| - 1.2*|vdsat|" --margin-val 0.05 \
  -o /tmp/mos_report
```

---

## 文档导航

- 内置中文使用说明与自定义表达式/关键字指南：[HELP_CN.md](HELP_CN.md)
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
├── HELP_CN.md                                 # 内置中文使用说明与自定义表达式/关键字指南
├── bilibili_guide.md
├── LICENSE
├── versions/
│   ├── ciw/virtuoso_mos_region_report_ciw.il  # 版本一：CIW 轻量版
│   └── ui/virtuoso_mos_region_report_ui.il    # 版本二：UI 按钮集成版
├── scripts/
│   ├── report_mos_regions.py                  # 核心解析引擎（Python 3.6+）
│   ├── help_viewer_cn.py                      # GTK3/Pango 高清中文帮助窗口（免疫 LC_ALL=C 乱码）
│   └── watch_dc_report.py                     # 可选：DC 仿真完成自动监听
├── assets/
│   └── mos_region.xpm                         # 16x16 工具栏图标
├── docs_images/                               # 配套实机截图与说明配图
└── references/
    └── dcoppoint-format.md                    # PSF 格式参考
```

## License

MIT License. See [LICENSE](LICENSE).
