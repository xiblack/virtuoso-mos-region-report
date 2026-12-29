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
- **自适应响应式窗口**：基于 IC617 `hiCreateLayoutForm` 弹性盒布局，自动适配当前屏幕分辨率，所有按钮、多维筛选栏与 12 列可排序表格随拖拉缩放同步自适应。
- **跨层级原理图一键高亮**：选中表格任意器件点击 `Open / Highlight selected`，自动逐级下钻打开最深层子原理图并高亮选中目标 MOS 管（兼容大小写与子模块展平兜底）。
- **信号安全与防缓存异常**：底层采用 `ipcBeginProcess + ipcWait` 替代 `system()`，避免 Virtuoso 定时器信号中断返回 `-1`；支持容器本地路径 `~/.vbr_mos_region_report/` 免疫共享挂载 FUSE 缓存异常。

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

# 解析多 Corner ADE XL / Maestro 历史目录
python3 scripts/report_mos_regions.py \
  --history-dir /path/to/results/maestro/Interactive.0 \
  --rdb /path/to/results/maestro/Interactive.0.rdb \
  --history-name Interactive.0 \
  --design lib/cell/maestro \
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
