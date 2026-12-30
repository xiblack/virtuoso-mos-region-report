# Virtuoso MOS 工作区检查工具（`virtuoso-mos-region-report`）功能说明与使用指导手册

---

## 一、工具简介

`virtuoso-mos-region-report` 是一套面向 **Cadence Virtuoso（IC 6.1.7+）+ Spectre** 模拟电路设计流程的 MOS 管 DC 工作区检查工具。它在仿真完成后自动解析单次或多 Corner（PVT）DC 工作点结果（`dcOpInfo.info`），汇总电路中所有层次下 MOS 管的关键直流参数，自动标出非饱和区器件（`region != 2` 记为 `FLAG`），并在 Virtuoso 原生自适应窗口中支持多维即时筛选、列排序及跨层级原理图一键定位高亮。

工具对原理图、ADE 设置和仿真数据库保持**完全只读**，不会修改任何电路网表或仿真配置。

---

## 二、两个版本对比与选型建议

为了同时满足“零界面侵入 / 公司受控环境”和“日常高频一键操作”两类使用场景，本 Skill 拆分为两个独立版本，**共享同一套 Python 解析后端与自适应报告窗口**：

| 对比项 | 版本一：CIW 轻量版 (`virtuoso_mos_region_report_ciw.il`) | 版本二：UI 按钮版 (`virtuoso_mos_region_report_ui.il`) |
| --- | --- | --- |
| **加载方式** | 仅在 CIW 中 `load(...)` 即可 | 在 CIW 中 `load(...)`，或写入 `~/.cdsinit` 启动自动加载 |
| **窗口工具栏按钮** | **不安装**（零 UI 修改） | **自动安装**独立 `MOS` 工具栏按钮（Maestro / ADE XL / ADE L / Schematic 顶层及子电路） |
| **History 右键菜单** | **不注册**（不覆盖 `axlGetDataViewHistoryUserMenu`） | **自动注册** `MOS DC Region Report` 右键菜单 |
| **后台定时器** | **无**（不启动 `hiRegTimer` 轮询） | 轻量 2 秒轮询，自动为后续新打开窗口补挂按钮（自动排除 CIW 与波形窗口） |
| **核心功能** | 完全一致：多 Corner / `.rdb` 解析、二进制 PSF 自动转换、自适应表格、筛选、排序、跨层级高亮、最小化/恢复 | 完全一致，且同时保留全部 CIW 命令 |
| **推荐场景** | 公司已有自定义 `~/.cdsinit` 菜单、担心钩子冲突、或仅偶尔按需调用 | 日常模拟设计调试、多 Corner PVT 迭代回归，仿真结束鼠标一键查看 |

---

## 三、目录结构与部署安装

### 3.1 目录结构

```text
virtuoso-mos-region-report/
├── SKILL.md                                   # Skill 元数据与速查入口
├── MANUAL.md                                  # 本手册（功能说明与使用指导）
├── HELP_CN.md                                 # 内置中文帮助文档与自定义表达式/关键字速查
├── versions/
│   ├── ciw/
│   │   └── virtuoso_mos_region_report_ciw.il  # 【版本一】纯 CIW load 版
│   └── ui/
│       └── virtuoso_mos_region_report_ui.il   # 【版本二】UI 按钮集成版
├── scripts/
│   ├── report_mos_regions.py                  # 核心解析引擎（Python 3.6+）
│   ├── help_viewer_cn.py                      # GTK3/Pango 中文帮助窗口（免重启解决 LC_ALL=C 乱码）
│   └── watch_dc_report.py                     # 可选：DC 仿真完成监听脚本
├── assets/
│   └── mos_region.xpm                         # 工具栏 16x16 图标
└── references/
    └── dcoppoint-format.md                    # PSF / dcOpInfo 解析格式说明
```

### 3.2 环境要求

- **Cadence Virtuoso**：已实测验证 **IC 6.1.7-64b**（支持 `hiCreateLayoutForm`、`ipcBeginProcess`/`ipcWait`、ADE XL / Maestro / ADE L）。
- **Python 3**：容器或 Linux 服务器内需有 `python3`（兼容 **Python 3.6+**，仅依赖标准库 `sqlite3` / `csv` / `json` / `subprocess` 等，无需安装第三方包）。
- **Cadence `psf` 命令**：位于 `PATH`（如 `$CDSHOME/bin/psf`），用于自动将 ADE XL / Maestro 默认输出的二进制 PSF 转为 ASCII 解析。

### 3.3 安装部署指南（随包相对路径自动定位，支持任意目录直接加载）

本工具**无需 `root` 权限**、**无需安装第三方 Python 包**、对电路与仿真结果**完全只读**。

#### 默认用法（零配置，解压到任意目录即用）
将整个仓库目录放到任意位置（个人目录或公司公共只读目录均可，保持 `versions/`、`scripts/`、`assets/`、`HELP_CN.md` 在同一包目录内），直接在 Virtuoso CIW 或 `~/.cdsinit` 中 `load("<任意路径>/versions/ui/virtuoso_mos_region_report_ui.il")`（或 `ciw` 版）即可。

加载时脚本会自动通过 `get_filename(piport)` 识别当前 `.il` 所在位置，并按以下优先级相对定位 `scripts/`、`assets/` 和 `HELP_CN.md`（使用真实 `infile()` 打开校验而非仅 `stat`）：
1. 环境变量 `$VBR_MOS_REGION_SKILL_DIR`（若显式配置，可用于强制覆盖）；
2. **当前 `load()` 的 `.il` 所属包根目录**（自动向上兼容 `./`、`../`、`../../`，跟随下载包任意移动）；
3. 当前工作目录 `getWorkingDir()`；
4. 可选本地镜像 `~/.vbr_mos_region_report/`（仅在 Docker Desktop FUSE 共享挂载出现缓存 `ENOENT` 时作为镜像兜底）。

> **公司 Linux 服务器补充提示**：
> - 离线内网服务器直接上传解压压缩包即可；启动 Virtuoso 的 shell 需保证 `which python3`（3.6+）和 `which psf` 可用（如老 RHEL 服务器需先 `module load python/3.x`，或通过 `export VBR_MOS_REGION_PYTHON=/path/to/python3` 指定 Python 3 路径）；
> - 如只拷贝了单个 `.il` 而未带 `scripts/`，可在 CIW 调用 `VBRMOSRegionSetPackageDir("/path/to/virtuoso-mos-region-report")` 指定包目录；
> - 若服务器未安装 GTK3（`python3-gobject`）或中文字体，可用 `VBRMOSRegionReportShowHelp("expr" "en")` 打开原生英文帮助窗口，或查看 `mos_regions.html` / `HELP_CN.md`。

### 3.4 配置开机自动加载（可选）

若希望每次启动 Virtuoso 自动生效，在 `~/.cdsinit` 中任选其一加入：

```lisp
;; 仅加载 CIW 轻量版（零界面修改）
load("<skill_dir>/versions/ciw/virtuoso_mos_region_report_ciw.il")

;; 或加载 UI 按钮集成版（自动挂载按钮与右键菜单）
;; load("<skill_dir>/versions/ui/virtuoso_mos_region_report_ui.il")
```

---

## 四、版本一：CIW 轻量版使用指南

### 4.1 加载脚本

在 Virtuoso CIW 命令行输入：

```lisp
load("<skill_dir>/versions/ciw/virtuoso_mos_region_report_ciw.il")
```

加载后 CIW 会打印命令速查表，不会修改任何窗口工具栏或菜单。

### 4.2 常用 CIW 命令详解

#### 1) 一键自动连接当前仿真结果（最常用）
```lisp
VBRMOSRegionReportOpen()
```
- 若当前打开了 **ADE XL / Maestro** 窗口，自动加载当前选中或最新的仿真历史（包含全部 Corner 与 `.rdb` Corner 名映射）并弹出自适应报告窗口；
- 若打开了 **ADE L** 窗口，自动读取其 `psf/dcOpInfo.info` 并弹出报告窗口；
- 若报告窗口之前被最小化且历史未变，直接恢复显示；
- 也可传入已生成的报告目录直接打开表格：`VBRMOSRegionReportOpen("/tmp/my_report")`。

#### 2) 指定 ADE XL / Maestro 会话与历史
```lisp
;; 自动读取当前活动 ADE XL / Maestro 会话的选中或最新历史
VBRMOSRegionReportFromADE()

;; 指定会话名和历史名（例如加载指定历史 Interactive.0）
VBRMOSRegionReportFromADE("<adeSession>" "Interactive.0")

;; 同时指定输出目录
VBRMOSRegionReportFromADE("<adeSession>" "Interactive.0" "/tmp/ldo_mos_report")
```

#### 3) 解析单次 Spectre DC 结果（命令行仿真 / 独立网表）
```lisp
;; 直接指定 dcOpInfo.info 文件（自动兼容 ASCII 和二进制 BINPSF）
VBRMOSRegionReport(
  "/path/to/run.raw/dcOpInfo.info"
  "/tmp/mos_report"
)

;; 指定包含 run.raw/dcOpInfo.info 的 run 目录
VBRMOSRegionReportFromRun(
  "/path/to/sim_runs/nominal"
  "/tmp/mos_report"
)

;; 自动递归搜索 runRoot 下最新修改的 dcOpInfo.info
VBRMOSRegionReportAuto(
  "/path/to/sim_runs"
  "/tmp/mos_report_auto"
)
```

#### 4) 打开已有 CSV 报告表格 / 跨层级原理图定位
```lisp
;; 打开已生成的报告目录中的 mos_regions.csv
VBRMOSRegionReportShowTable("/tmp/mos_report")

;; 自定义饱和裕量预警规则（SI 单位，不区分 PMOS/NMOS，统一取绝对值筛选）
VBRMOSRegionSetMarginRule("|Vds|-|Vdsat|(V)" "<" 0.1)
VBRMOSRegionSetMarginRule("|Vds|/|Vdsat|" "<" 1.5)
VBRMOSRegionSetMarginRule("Custom" "<" 0.05 "|vds| - 1.2*|vdsat|")
VBRMOSRegionReportShowHelp("expr")  ;; 打开中文帮助文档（支持 CN / EN 一键切换）

;; 直接根据器件层次路径跳转打开对应原理图并高亮目标 MOS 管
VBRMOSRegionReportOpenPath("I_DUT.I_EA.M6")

;; 恢复被最小化的报告窗口
VBRMOSRegionReportShowHidden()

;; 查看全部 CIW 命令速查
VBRMOSRegionReportHelp()
```

#### 5) 可选：后台监听 DC 仿真完成自动弹窗
```lisp
;; 仿真启动前挂载监听（忽略旧结果，等待新 dcOpInfo.info 写入稳定后自动弹窗）
VBRMOSRegionReportWatch("/path/to/sim_runs" "/tmp/watch_report")

;; 停止监听
VBRMOSRegionReportStopWatch("/tmp/watch_report")
```

---

## 五、版本二：UI 按钮版使用指南

### 5.1 加载脚本

在 Virtuoso CIW 输入（或写入 `~/.cdsinit`）：

```lisp
load("<skill_dir>/versions/ui/virtuoso_mos_region_report_ui.il")
```

加载后工具会立即在当前所有 **Maestro、ADE XL、ADE L、Schematic** 窗口顶部挂载独立的 `MOS` 工具栏按钮，并通过 2 秒轮询自动为后续新打开的窗口挂载按钮。

> 设计细节：每个窗口拥有独立工具栏实例（`VBRMOSRegionToolbar_<winNum>`），按钮回调显式绑定所在窗口句柄 `window(<winNum>)`，不会出现多窗口互相抢占按钮或焦点串窗；CIW（`window(1)`）和波形窗口不会被挂载。

### 5.2 五大 UI 入口操作说明

1. **Maestro / ADE XL 窗口顶部工具栏 `MOS` 按钮**
   - DC 仿真完成后，直接点击 Maestro / ADE XL 窗口顶部的 **`MOS`** 按钮；
   - 自动读取该会话当前选中（或最新）的仿真历史（包括只读视图运行生成的 `Interactive.0` 等），批量解析全部 Corner 的 `dcOpInfo.info` 并关联 `.rdb` Corner 名，弹出报告窗口。

2. **ADE XL / Maestro -> Data View -> History 右键菜单**
   - 切到左侧 **Data View -> History** 面板；
   - 右键任意一条历史记录（如 `Interactive.0`、`Interactive.0`、`MonteCarlo.6` 等）；
   - 点击 **`MOS DC Region Report`**，直接加载该条指定历史的结果。

3. **Schematic 原理图窗口工具栏 `MOS` 按钮（支持顶层 Testbench 与任意子电路）**
   - 在顶层 Testbench（如 `ldo_tb_dc`）或任意子模块原理图（如 `ldo_ea`、`ldo_top`）顶部点击 **`MOS`**；
   - 工具自动查找同库 / 同 Testbench 的已打开 ADE XL / Maestro / ADE L 会话；
   - 若刚跑完新仿真（历史已更新），自动刷新加载最新结果；若历史未变且窗口只是被最小化，直接无损恢复显示。

4. **ADE L / Test Editor 窗口工具栏 `MOS` 按钮**
   - 在 ADE L 窗口完成 DC 仿真后，点击顶部 **`MOS`** 按钮，自动读取 `asiGetResultsPsfDir` / `asiGetPsfDir` 下的 `dcOpInfo.info` 并打开报告窗口。

5. **主报告窗口顶部历史切换栏**
   - **`ADE History` 下拉框**：随时在当前 ADE XL / Maestro 会话的多条历史记录之间一键切换对比；
   - **`Load ADE/Maestro History` 按钮**：重新跑完仿真后，无需关闭报告窗口，直接点此按钮即可拉取最新选中历史并刷新全表。

---

## 六、自适应报告窗口功能详解

两个版本打开的报告窗口完全一致，基于 IC617 `hiCreateLayoutForm` 弹性盒式布局构建，窗口内所有控件与表格随拖拉缩放自动适配：

### 6.1 窗口分区与自适应规则

- **初始尺寸自适应屏幕**：自动调用 `hiGetMaxScreenCoords()` 获取当前屏幕分辨率，打开即完整适配屏幕，不出现按钮被裁切到屏幕外的问题（最小支持缩至 `680 × 440`）。
- **第 0 行（内置 Help 菜单栏，中英双语）**：`Help: Quick Guide | WARN Rules | Custom Expr | Filters & CIW API`，点击弹出可缩放帮助窗口，默认加载 [HELP_CN.md](HELP_CN.md) 展示中文使用说明、表达式写法及全部关键字速查，并支持一键 `Lang: CN / EN` 切换（也可在 CIW 运行 `VBRMOSRegionReportShowHelp("expr")` 或在 ADE History 右键菜单点击 `MOS DC Region Report Help`）。
- **第 1 行（历史来源栏）**：`ADE History` 下拉框、`Load ADE/Maestro History` 按钮、`Source` 来源路径标签，随窗口宽度按 `2:2:3` 伸缩。
- **第 2 行（多维筛选栏）**：`Corner`、`Status`（`All` / `FLAG+WARN` / `FLAG` / `WARN` / `OK`）、`Model`、`Region`，下拉切换后**即时刷新表格**。
- **第 3 行（可自定义饱和裕量预警栏 — 不区分 PMOS/NMOS，统一绝对值筛选）**：
  - `WARN Rule` 下拉框：由于 Spectre 对 NMOS 输出正电压、对 PMOS 输出负电压，内置 5 种规则均统一取绝对值筛选（一套规则覆盖全芯片 NMOS 与 PMOS，表格仍保留 Spectre 原始正负号）：
    - `|Vds|-|Vdsat|(V)`（默认 `< 5.000e-02`）：饱和压降裕量 `abs(vds) - abs(vdsat)`；
    - `|Vds|-|Vov|(V)`（`< 5.000e-02`）：过驱动裕量 `abs(vds) - (abs(vgs) - abs(vth))`；
    - `|Vgs|-|Vth|(V)`（`< 5.000e-02`）：过驱动电压幅值，检测弱反型/亚阈值边缘；
    - `|Vds|/|Vdsat|`（`< 1.200e+00`）：饱和比值，适合低压/Cascode 检查；
    - `gm/Id(1/V)`（`> 2.000e+01`）：跨导效率 `|gm/Id|` 检查；
    - `Custom`：自定义表达式模式。
  - `Op`（`<` / `<=` / `>` / `>=`）与 `Thresh`（SI 科学计数法阈值，如 `5.000e-02`、`200e-3`、`1.5`）。
  - `Custom Expr` 自定义表达式框（输入非空内容自动切到 `Custom` 模式，内置 AST 安全校验，完整教程见 [HELP_CN.md](HELP_CN.md)）：
    - 可用关键字（大小写不敏感，SI 国际单位 V / A / S）：
      - 原始带符号量（建议套 `|...|` 或 `abs()`）：`vds`、`vdsat`、`vgs`、`vth`、`ids`（别名 `id`）；
      - 预计算绝对值/常用量（NMOS 与 PMOS 统一为正）：`vds_eff`（`|vds|`）、`vdsat_eff`（`|vdsat|`）、`vgs_eff`（`|vgs|`）、`vth_eff`（`|vth|`）、`margin`（`|vds|-|vdsat|`）、`ratio`（`|vds|/|vdsat|`）、`vov`（`|vgs|-|vth|`）；
      - 小信号与其他：`gm`、`gds`、`gmoverid`（`|gm/Id|`）、`region`、`thresh`；
      - 运算符与函数：`+ - * / **`、`|x|` / `abs(x)`、`min()`、`max()`、`sqrt()`、`< <= > >= == !=`、`&&`/`and`、`||`/`or`、`!`/`not`。
    - **数值型表达式**（如 `|vds| - 1.2*|vdsat|`、`|vdsat|`、`gm / gds`）：结果直接更新到 `Margin(V)` 列并与 `Op` + `Thresh` 比较决定 `WARN`。
    - **布尔型表达式**（如 `|vds| - |vdsat| < 100e-3 || |vds|/|vdsat| < 1.25`、`margin < 0.1 && gmoverid > 12`）：对 `region == 2` 器件条件为真即标 `WARN`。
- **第 4 行（模块白名单 / 黑名单与快捷筛选）**：
  - `Include`（白名单）：只显示匹配的模块/器件（逗号、分号或空格分隔，大小写不敏感，如 `I_EA, I_BGR`）；
  - `Exclude`（黑名单）：屏蔽预期非饱和器件（如 `I_DIG, MN_SU, MN_PULL`）；
  - `Apply` / `Reset`：应用或一键恢复默认条件（`|Vds|-|Vdsat|(V) < 5.000e-02`）；
  - `FLAG + WARN`：一键只看非饱和区（`FLAG`）和低裕量预警（`WARN`）器件；
  - `Only FLAG`：一键只看硬性非饱和区（`region != 2`）器件。
- **第 5 行（实时统计栏）**：实时显示 `Showing X / Y rows | FLAG (region != 2): N | WARN (<当前规则>): W | OK: M`。
- **第 6 行（15 列统一 SI 科学计数法主表格）**：自动占据窗口全部剩余宽、高空间，点击任意列头即可升/降序排序。包含列：
  `Status`、`Corner`、`Hierarchy / device`、`Model`、`Type`（`NMOS`/`PMOS`）、`Region`、`Margin(V)`、`Ids`、`Vgs`、`Vds`、`Vth`、`Vdsat`、`Gm`、`Gds`、`Gm/Id`（所有电学列统一采用 SI 科学计数法）。
- **第 7 行（底部操作按钮栏，按 `2:1:1:1:1` 随宽自适应）**：
  - **`Open / Highlight selected`**：根据当前选中行的层次路径，自动从当前 ADE Testbench（或已打开原理图）逐级下钻，打开包含该 MOS 管的最深层原理图窗口并选中高亮目标器件（自动兼容实例名大小写差异，如 `I_ea` -> `I_EA`，并支持中间子模块被展平时的末级器件兜底匹配）。
  - **`Close`**：关闭报告窗口。
  - **`Minimize`**：隐藏窗口但保留全部当前数据与筛选状态（UI 版点击任意 `MOS` 按钮恢复；CIW 版运行 `VBRMOSRegionReportShowHidden()` 或 `VBRMOSRegionReportOpen()` 恢复）。
  - **`Maximize`**：按当前屏幕尺寸自动最大化铺满并重绘表格。
  - **`Restore`**：恢复到适配当前屏幕的默认窗口尺寸。

### 6.2 生成的持久化文件

每次解析都会在输出目录（ADE 模式默认 `/tmp/vbr_mos_ade_<design>_<history>/`）生成 4 个标准文件：
- `mos_regions.csv`：表格原始数据，可直接用 Excel / Python 二次分析；
- `mos_regions.json`：含元数据与全部器件字段的结构化 JSON；
- `mos_regions.html`：独立网页报告，默认预筛选 `region != 2`；
- `mos_regions_summary.txt`：纯文本摘要（总管数、Corner 列表、异常管清单）。

---

## 七、Spectre 仿真前提与 `region` 数值说明

### 7.1 仿真设置要求

确保 DC 仿真保存了直流工作点信息（ADE 中勾选 **DC -> Save DC Operating Point** 即可），等效 Spectre 网表语句：

```spectre
dcOp dc
dcOpInfo info what=oppoint where=rawfile
saveOptions options save=allpub currents=all
```

### 7.2 `region` 工作区数值解读

工具严格保留 Spectre 输出的原始整数 `region`，不做隐式篡改。常见 BSIM3/BSIM4/PSP 模型含义如下（具体以 PDK 模型文档为准）：

| `region` 值 | 常见含义 | 本工具标记 |
| --- | --- | --- |
| `0` | 截止区（Cutoff） | `FLAG` |
| `1` | 线性区 / 三极管区（Triode / Linear） | `FLAG` |
| `2` | 饱和区（Saturation） | `OK` |
| `3` | 亚阈值区（Subthreshold） | `FLAG` |
| `4` | 击穿区（Breakdown） | `FLAG` |

> 注意：`FLAG` 仅表示需要设计者重点复核，不代表电路必然错误。例如启动电路关断后的开关管处于 `0`、LDO 压差极限下功率管进入 `1`、弱反型偏置管处于 `3`，均需结合电路意图和 PVT Corner 综合判断。

---

## 八、常见问题排查（FAQ）

1. **ADE XL / Maestro 跑完仿真后，历史名带 `.RO`（如 `Interactive.0`）能否识别？**
   - 可以。当 Maestro/ADE XL 视图以只读模式打开并运行时，Virtuoso 会将历史和 `.rdb` 写入仿真结果目录的 `Interactive.0`。脚本会自动从 `axlGetHistoryResults` 和仿真结果目录定位该历史及 `.rdb`。
2. **ADE XL / Maestro 默认输出二进制 PSF，需要改成 `psfascii` 吗？**
   - 不需要。`report_mos_regions.py` 会自动检测文件头 `BINPSF` / 空字节，并在后台自动调用 Cadence `psf -i <in> -o <tmp>` 转换后解析，完成后清理临时文件。
3. **之前出现 `parser returned status 2`（找不到 `report_mos_regions.py`）怎么办？**
   - 这是 Docker Desktop `<shared_mount>` FUSE 共享挂载在宿主机覆盖文件后产生的陈旧 dentry 缓存。按第 **3.3 节**将脚本同步到容器本地目录 `~/.vbr_mos_region_report/scripts/` 即可根治；同时 SKILL 内已内置 `infile()` 真可读检测与父目录缓存刷新兜底。
4. **为什么旧版 `system()` 偶尔在跑完仿真后返回 `status -1`？**
   - Virtuoso 的 `hiRegTimer` / 内部 `SIGALRM`、`SIGCHLD` 会打断 `system()` 导致 `EINTR (-1)`。当前两个版本均已全面改为 Cadence 信号安全的 `ipcBeginProcess + ipcWait + ipcGetExitStatus`，彻底消除该问题。
5. **如何确认当前加载的是 CIW 版还是 UI 版？**
   - 在 CIW 执行 `VBRMOSRegionReportHelp()`，标题行会明确显示 `(CIW Edition)` 或 `(UI Button Edition)`。
6. **只想命令行跑 Python 解析脚本（不进 Virtuoso）怎么用？**
   ```bash
   # 解析单个 dcOpInfo.info
   python3 scripts/report_mos_regions.py /path/to/psf/dcOpInfo.info -o /tmp/mos_out

   # 解析整个 ADE XL / Maestro 历史目录（自动多 Corner + .rdb 名称映射）
   python3 scripts/report_mos_regions.py \
     --history-dir /path/to/simulation/demo_lib/demo_tb/maestro/results/maestro/Interactive.0 \
     --rdb /path/to/simulation/demo_lib/demo_tb/maestro/results/maestro/Interactive.0.rdb \
     --history-name Interactive.0 \
     --design lib/cell/maestro \
     -o /tmp/mos_out
   ```
