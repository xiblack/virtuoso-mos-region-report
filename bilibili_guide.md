# 告别手点查管！Virtuoso MOS 工作区一键检查工具双版本发布（CIW 轻量版 & UI 按钮版）

做模拟 IC 设计的同学一定深有体会：每次跑完多 Corner PVT 直流仿真，为了确认电路里所有 MOS 管是不是都稳稳待在饱和区（`region == 2`），不得不一层层点进子电路、一个个切换 Corner 逐管核对——既费时间，又很容易漏管。

为了彻底解决这个痛点，我基于 **Cadence Virtuoso SKILL + Python** 封装了一套 **MOS 工作区一键检查工具（`virtuoso-mos-region-report`）**，并在 **Virtuoso IC 6.1.7 + Spectre** 环境下完成了多电路实测。

考虑到不同工程师与公司环境的使用规范差异，工具专门拆分为**两个独立版本**：

- **版本一：CIW 轻量版**（仅需在 CIW 中 `load` 脚本，零 UI 侵入、不占右键菜单、无后台定时器）
- **版本二：UI 按钮集成版**（自动挂载全界面 `MOS` 工具栏按钮与 History 右键菜单，仿真完鼠标一点直达）

本文一次性讲清两个版本的功能区别、部署方法、使用指导与实测效果，直接收藏照抄就能上手！

---

## 一、核心痛点与工具亮点

这套工具对原理图、ADE 设置和仿真数据库保持**完全只读**，不会改动任何电路网表或仿真配置，核心特性如下：

1. **自动兼容二进制 & ASCII PSF**：ADE XL / Maestro 默认输出二进制 PSF（`BINPSF`），工具自动识别并调用 Cadence `psf` 转换解析，且已兼容 `psf` 输出的末尾小数点浮点格式（如 `143068.`）、`NaN`、`Inf` 等边界情况，列对齐 100% 精准。
2. **多 Corner 自动聚合与精准命名**：递归扫描历史目录下的全部 Corner，自动读取 `.rdb` SQLite 数据库映射 `Nominal`、`FF_27`、`SS_27` 等真实名称，并兼容只读模式运行生成的 `.RO` 历史。
3. **非饱和区自动标红 `FLAG`**：严格保留 Spectre 原始整数 `region` 值，`region == 2` 标为 `OK`，其余统一标为 `FLAG` 方便重点复核。
4. **全自适应响应式窗口**：基于 IC617 原生 `hiCreateLayoutForm` 弹性盒布局，自动读取当前屏幕分辨率适配大小；拖拉缩放窗口时，所有按钮、筛选框与 12 列数据表同步自适应，不会裁切出屏。
5. **跨层级原理图一键高亮**：表格选中任意行点击 `Open / Highlight selected`，自动从当前 Testbench 逐级下钻打开最深层子原理图并高亮选中目标 MOS 管（兼容实例名大小写差异与子模块展平兜底）。
6. **信号安全不卡顿**：底层全面改用 Cadence 信号安全的 `ipcBeginProcess + ipcWait`，彻底规避 Virtuoso 定时器中断 `system()` 返回 `-1` 的经典坑。

> 【插图 1：`docs_images/01_cover.png` — 工具封面与核心工作流一览】

---

## 二、两个版本有什么区别？怎么选？

两版**共用同一套 Python 解析后端与自适应报告窗口**，核心能力完全一致，区别仅在于调用入口和界面侵入程度：

| 对比维度 | CIW 轻量版 | UI 按钮集成版 |
| --- | --- | --- |
| 脚本文件 | `virtuoso_mos_region_report_ciw.il` | `virtuoso_mos_region_report_ui.il` |
| 启动方式 | CIW 手动 `load` | CIW `load` 或写入 `~/.cdsinit` |
| 窗口工具栏按钮 | 不挂载（零 UI 修改） | 自动挂载独立 `MOS` 按钮 |
| History 右键菜单 | 不覆盖任何菜单钩子 | 自动添加 `MOS DC Region Report` |
| 后台定时器 | 无 | 2 秒轻量自动补挂（排除 CIW） |
| 推荐人群 | 受控公司环境、防菜单冲突 | 日常高频迭代、鼠标一键排查 |

**一句话选型建议**：
- 公司环境规范严格、已有自定义 `~/.cdsinit` 菜单或仅偶尔按需检查 -> 选 **CIW 轻量版**；
- 自己日常高频调电路、跑多 Corner 回归 -> 强烈推荐 **UI 按钮集成版**！

> 【插图 2：`docs_images/03_compare.png` — CIW 轻量版 vs UI 按钮版功能对比】

---

## 三、30 秒部署准备

### 1. 环境要求

- Cadence Virtuoso（已实测 **IC 6.1.7-64b** + **Spectre MMSIM 15.1**）
- Linux / 容器内具备 `python3`（兼容 **Python 3.6+**，仅依赖标准库，无需安装任何第三方包）
- DC 仿真勾选 **Save DC Operating Point**（等效网表包含 `dcOpInfo info what=oppoint where=rawfile`）

### 2. 推荐同步解析脚本到本地目录（防共享挂载缓存异常）

如果使用 Docker / 虚拟机挂载 `<shared_mount>` 共享目录，建议把解析脚本同步一份到容器本地目录 `~/.vbr_mos_region_report/`，避免宿主机覆盖文件后 FUSE 目录项缓存导致的找不到脚本问题：

```bash
mkdir -p ~/.vbr_mos_region_report/scripts
/bin/cp -f <skill_dir>/scripts/report_mos_regions.py ~/.vbr_mos_region_report/scripts/
/bin/cp -f <skill_dir>/scripts/watch_dc_report.py ~/.vbr_mos_region_report/scripts/
/bin/cp -f <skill_dir>/assets/mos_region.xpm ~/.vbr_mos_region_report/mos_region.xpm
```

---

## 四、版本一：CIW 轻量版使用指导

打开 Virtuoso 后，只需在 CIW 命令行加载脚本并调用入口命令，**零工具栏改动、零菜单覆盖**：

```lisp
load("<skill_dir>/versions/ciw/virtuoso_mos_region_report_ciw.il")
VBRMOSRegionReportOpen()
```

### 常用 CIW 命令速查

```lisp
;; 1. 一键自动连接当前打开的 ADE XL / Maestro / ADE L 会话（最常用）
VBRMOSRegionReportOpen()

;; 2. 读取当前活动 ADE XL / Maestro 选中或最新的仿真历史
VBRMOSRegionReportFromADE()

;; 3. 指定会话名和历史名（如历史记录 Interactive.0）
VBRMOSRegionReportFromADE("<adeSession>" "Interactive.0")

;; 4. 解析单个 dcOpInfo.info 文件（独立 Spectre 仿真同样适用）
VBRMOSRegionReport("/path/to/psf/dcOpInfo.info" "/tmp/mos_report")

;; 5. 打开已有报告目录中的 mos_regions.csv
VBRMOSRegionReportShowTable("/path/to/dc_report")

;; 6. 直接按层次路径跳转打开对应原理图并高亮 MOS 管
VBRMOSRegionReportOpenPath("I_DUT.I_EA.M6")

;; 7. 恢复最小化的报告窗口 / 查看完整命令帮助
VBRMOSRegionReportShowHidden()
VBRMOSRegionReportHelp()
```

> 【插图 3：`docs_images/04_ciw.png` — CIW 轻量版命令速查】

---

## 五、版本二：UI 按钮集成版使用指导

在 CIW 执行（或直接写入 `~/.cdsinit` 实现启动自动生效）：

```lisp
load("<skill_dir>/versions/ui/virtuoso_mos_region_report_ui.il")
```

加载完成后全程无需再敲命令，**五大 UI 入口直接可用**：

1. **Maestro / ADE XL 工具栏 `MOS` 按钮**：每个窗口拥有独立工具栏实例，点击一键加载该会话当前选中或最新的仿真历史（自动兼容 `.RO` 只读历史）。
2. **Data View -> History 右键菜单**：右键任意一条历史记录，直接选择 `MOS DC Region Report`。
3. **Schematic 原理图工具栏 `MOS` 按钮**：在顶层 Testbench 或任意子电路原理图顶部点击 `MOS`，自动匹配同库已打开的 ADE 会话并刷新最新仿真结果。
4. **ADE L / Test Editor 工具栏 `MOS` 按钮**：精准识别真实 ADE L 窗口（不会误挂载到 CIW），一键读取最新 `psf/dcOpInfo.info`。
5. **主报告窗口顶部历史直连栏**：内置 `ADE History` 下拉框与 `Load ADE/Maestro History` 按钮，无需关闭窗口即可自由切换不同历史或刷新最新结果。

> 【插图 4：`docs_images/05_ui.png` — UI 按钮集成版五大一键入口】

---

## 六、真实电路实测效果展示

### 实测案例 1：Maestro 多 Corner LDO 直流仿真（全 UI 入口 + 跨层级高亮）

在 Virtuoso 6.1.7 中对 `demo_lib/ldo_tb_dc/maestro`（`Nominal`、`FF_27`、`SS_27` 共 3 个 Corner、27 颗 MOS 管）完成全流程验证：

- **全入口一键拉取**：Maestro 工具栏 `MOS`、History 右键菜单、顶层 `ldo_tb_dc` 与子电路 `ldo_ea` 工具栏全部一键成功加载 `Interactive.0`；`Load` 按钮 5 次连测 + 底层 `ipcWait` 10 次压测 **100% 零中断**。
- **单窗口即时筛选**：点击 `Only FLAG (region != 2)` 瞬间从 27 行中筛出 **4 条**非饱和区记录；叠加 `Corner = SS_27` + `Device = M6` 精准锁定误差放大器管 `I_DUT.I_EA.M6`（`region = 1`，`Vds = 95 mV`）。
- **跨层级高亮**：选中 `I_DUT.I_EA.M6` 点击 `Open / Highlight selected`，自动逐级下钻打开 `ldo_ea` 原理图并高亮选中 `M6`；选中 `I_DUT.MPA` 自动打开 `ldo_top` 并高亮 `MPA`。
- **自适应窗口实测**：在 `1014 x 707` 桌面下初始自适应为 `974 x 651`，缩至 `680 x 420` 或 `Maximize`（`998 x 671`）时所有按钮与 12 列数据表平滑伸缩无裁切；`Minimize` 隐藏后再次点 `MOS` 无损恢复。

> 【插图 5：`docs_images/06_demo.png` — 自适应报告窗口与跨层级高亮实测效果】

### 实测案例 2：3.3V Bandgap 3-Corner PVT DC 工作区全核查

对自研 3.3V Bandgap 电路（`demo_lib/bandgap_tb`，17 颗 MOS 管）运行 Spectre 3 Corner 直流仿真（`TT 27C 3.3V`、`FF -40C 3.63V`、`SS 125C 2.97V`），解析共 **51 条记录**：

| 核查结果 | 数量 | 具体器件与工程复核结论 |
| --- | --- | --- |
| `OK`（`region == 2`） | 45 条 | 全部 15 颗核心/偏置/折叠共源共栅 OTA 管在三 Corner 下均稳定饱和 |
| `FLAG`（`region == 1`） | 3 条 | 仅启动检测管 `I_BGR.MN_SU`（`Vds ≈ 11.6 mV`，将启动节点拉低，预期正常） |
| `FLAG`（`region == 0`） | 3 条 | 仅启动下拉管 `I_BGR.MN_PULL`（`Ids ≈ 3 fA`，启动后彻底关断，预期正常） |

短短几秒钟就完成了三 Corner 下全部 51 颗次 MOS 管的工作区签核，输出基准电压 `VREF` 在 TT/FF/SS 下分别为 `1.2000 V` / `1.2102 V` / `1.1872 V`。

---

## 七、输出文件与 `region` 数值速查

除原生自适应窗口外，每次解析还会自动输出 4 份文件（ADE 模式默认位于 `/tmp/vbr_mos_ade_<design>_<history>/`）：

- `mos_regions.csv`：原始表格数据，方便 Excel / Python 二次分析；
- `mos_regions.json`：结构化 JSON，适合接入自动化回归脚本；
- `mos_regions.html`：独立网页报告，默认预筛选非饱和区器件；
- `mos_regions_summary.txt`：纯文本核查摘要。

**常见 Spectre `region` 数值含义**（具体以所用 PDK 模型文档为准）：

| region 值 | 常见工作区 | 工具标记 |
| --- | --- | --- |
| `0` | 截止区（Cutoff） | `FLAG` |
| `1` | 线性区 / 三极管区（Triode） | `FLAG` |
| `2` | 饱和区（Saturation） | `OK` |
| `3` | 亚阈值区（Subthreshold） | `FLAG` |
| `4` | 击穿区（Breakdown） | `FLAG` |

> 提示：`FLAG` 表示需要工程师结合电路设计意图重点复核（如启动关断管处于 `0`、LDO 压差极限下功率管处于 `1`），并不直接等同于电路错误。

---

## 八、总结

这套 **CIW 轻量版 + UI 按钮集成版** 双版本 MOS 工作区检查工具，把多 Corner 直流仿真后原本需要十几分钟的人工逐管核查，压缩到 **3 秒钟一键定位高亮**。

> 【插图 6：`docs_images/07_outro.png` — 三步快速上手总结】

觉得有用的话欢迎点赞、收藏、转发给一起调电路的小伙伴，也欢迎在评论区聊聊你平时在 Virtuoso / ADE XL / Maestro 中最想要哪些效率脚本！
