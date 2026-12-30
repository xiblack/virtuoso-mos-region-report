# 告别手点查管！Virtuoso MOS 工作区一键检查工具双版本发布（附 IC 6.1.7 实机效果）

做模拟 IC 设计的同学一定深有体会：每次跑完多 Corner PVT 直流仿真，为了确认电路里所有 MOS 管是不是都稳稳待在饱和区（region == 2），不得不一层层点进子电路、一个个切换 Corner 逐管核对——既费时间，又很容易漏管。

为了彻底解决这个痛点，我基于 Cadence Virtuoso SKILL + Python 封装了一套 MOS 工作区一键检查工具（virtuoso-mos-region-report），并在 Virtuoso IC 6.1.7 + Spectre 环境下完成了多电路实机验证，代码已开源：

GitHub 地址：https://github.com/xiblack/virtuoso-mos-region-report

考虑到不同工程师与公司环境的使用规范差异，工具专门拆分为两个独立版本：

- **版本一：CIW 轻量版**：仅需在 CIW 中 load 脚本，零 UI 侵入、不占右键菜单、无后台定时器。
- **版本二：UI 按钮集成版**：自动挂载全界面 MOS 工具栏按钮与 History 右键菜单，仿真完鼠标一点直达。

本文结合 Virtuoso 6.1.7 真机截图，一次性讲清两个版本的功能区别、部署方式、操作指导与实测效果。

## 一、核心痛点与工具亮点

这套工具对原理图、ADE 设置和仿真数据库保持完全只读，不会改动任何电路网表或仿真配置，核心特性如下：

1. **自动兼容二进制与 ASCII PSF**：ADE XL / Maestro 默认输出二进制 PSF（BINPSF），工具自动识别并调用 Cadence psf 转换解析，且已兼容 psf 输出的末尾小数点浮点格式（如 143068.）、NaN、Inf 等边界情况，列对齐完全精准。
2. **多 Corner 自动聚合与精准命名**：递归扫描历史目录下的全部 Corner，自动读取 .rdb SQLite 数据库映射 Nominal、FF_27、SS_27 等真实名称，并兼容只读模式运行生成的 .RO 历史。
3. **非饱和区标红 FLAG + 可自定义饱和裕量预警 WARN（区分 NMOS/PMOS 正负号）**：严格保留 Spectre 原始整数 region 值（region != 2 记为 FLAG）；同时自动识别每颗器件的 NMOS/PMOS 极性并按正负号计算饱和裕量（NMOS 为 Vds - Vdsat，PMOS 为 Vdsat - Vds，不以绝对值掩盖反偏异常）。支持 5 种签核预设、自由比较符与 SI 科学计数法阈值，更支持用户自由编写 Custom 判断语句（如同时为 NMOS 和 PMOS 指定不同公式与裕量阈值），修改后毫秒级实时重算。
4. **模块白名单 / 黑名单即时过滤（Include / Exclude）**：支持一键过滤数字模块、启动管、开关管等预期非饱和器件（如 Exclude 填 MN_SU, MN_PULL），配合 FLAG + WARN 快捷按钮直击真实隐患。
5. **全自适应响应式窗口（15 列统一 SI 科学计数法）**：基于 IC 6.1.7 原生 hiCreateLayoutForm 弹性盒布局，自动读取当前屏幕分辨率适配大小；拖拉缩放窗口时，所有按钮、筛选框、自定义规则栏与 15 列数据表（Margin(V)/Ids/Vgs/Vds/Vth/Vdsat/Gm/Gds/Gm/Id 全部统一科学计数法）同步自适应。
6. **跨层级原理图一键高亮**：表格选中任意行点击 Open / Highlight selected，自动从当前 Testbench 逐级下钻打开最深层子原理图并高亮选中目标 MOS 管（兼容实例名大小写差异与子模块展平兜底）。
7. **信号安全不卡顿**：底层全面改用 Cadence 信号安全的 ipcBeginProcess + ipcWait，彻底规避 Virtuoso 定时器中断 system() 返回 -1 的经典坑。

## 二、两个版本有什么区别？怎么选？

两个版本共用同一套 Python 解析后端与自适应报告窗口，核心能力完全一致，区别仅在于调用入口和界面侵入程度：

### 版本一：CIW 轻量版

- 脚本文件：`versions/ciw/virtuoso_mos_region_report_ciw.il`
- 启动方式：在 CIW 手动执行 load
- 窗口工具栏按钮：不挂载（零 UI 修改）
- History 右键菜单：不覆盖任何菜单钩子
- 后台定时器：无
- 推荐人群：公司环境规范严格、已有自定义 ~/.cdsinit 菜单、担心钩子冲突或仅偶尔按需检查的工程师

### 版本二：UI 按钮集成版

- 脚本文件：`versions/ui/virtuoso_mos_region_report_ui.il`
- 启动方式：在 CIW 执行 load，或写入 ~/.cdsinit 开机自动加载
- 窗口工具栏按钮：自动在 Maestro / ADE XL / ADE L / 原理图挂载独立 MOS 按钮
- History 右键菜单：自动添加 MOS DC Region Report 一键入口
- 后台定时器：2 秒轻量自动补挂（自动排除 CIW 与波形窗）
- 推荐人群：日常高频调电路、跑多 Corner 回归、希望仿真结束鼠标一点直达的工程师

## 三、30 秒部署准备

### 1. 环境要求

- Cadence Virtuoso（已实测 IC 6.1.7-64b + Spectre MMSIM 15.1）
- Linux / 容器内具备 python3（兼容 Python 3.6+，仅依赖标准库，无需安装任何第三方包）
- DC 仿真勾选 Save DC Operating Point（等效网表包含 dcOpInfo info what=oppoint where=rawfile）

### 2. 同步解析脚本到本地目录（推荐）

将仓库中的 scripts/ 与 assets/ 复制到用户目录 ~/.vbr_mos_region_report/，可避免容器共享挂载缓存导致的找不到脚本问题：

```bash
mkdir -p ~/.vbr_mos_region_report/scripts ~/.vbr_mos_region_report/assets
cp -f scripts/report_mos_regions.py ~/.vbr_mos_region_report/scripts/
cp -f scripts/watch_dc_report.py ~/.vbr_mos_region_report/scripts/
cp -f assets/mos_region.xpm ~/.vbr_mos_region_report/assets/
```

## 四、版本一：CIW 轻量版使用指导

打开 Virtuoso 后，只需在 CIW 命令行加载脚本并调用入口命令，零工具栏改动、零菜单覆盖：

```text
load("/path/to/versions/ciw/virtuoso_mos_region_report_ciw.il")
VBRMOSRegionReportOpen()
```

![Virtuoso CIW 加载 CIW 轻量版实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_01_ciw_edition.png)

### 常用 CIW 命令速查

- **自动连接当前 ADE XL / Maestro / ADE L 会话（最常用）**：

```text
VBRMOSRegionReportOpen()
```

- **读取当前活动 ADE XL / Maestro 选中历史，或指定会话与历史名**：

```text
VBRMOSRegionReportFromADE()
VBRMOSRegionReportFromADE("<adeSession>" "Interactive.0")
```

- **解析单个 dcOpInfo.info 或直接打开已有 CSV 报告目录**：

```text
VBRMOSRegionReport("/path/to/psf/dcOpInfo.info" "/tmp/mos_report")
VBRMOSRegionReportShowTable("/path/to/dc_report")
```

- **按层次路径高亮原理图 MOS 管 / 恢复最小化窗口 / 打印帮助**：

```text
VBRMOSRegionReportOpenPath("I_DUT.I_EA.M6")
VBRMOSRegionReportShowHidden()
VBRMOSRegionReportHelp()
```

## 五、版本二：UI 按钮集成版使用指导

在 CIW 执行下面一行（或写入 ~/.cdsinit 实现启动自动生效）：

```text
load("/path/to/versions/ui/virtuoso_mos_region_report_ui.il")
```

加载完成后全程无需再敲命令，五大 UI 入口直接可用：

1. **Maestro / ADE XL 工具栏 MOS 按钮**：窗口顶部自动挂载独立工具栏按钮，点击一键加载当前选中或最新的仿真历史（自动兼容 .RO 只读历史）。
2. **Data View -> History 右键菜单**：右键任意一条历史记录，直接选择 MOS DC Region Report。
3. **Schematic 原理图工具栏 MOS 按钮**：在顶层 Testbench 或任意子电路原理图顶部点击 MOS，自动匹配同库已打开的 ADE 会话并刷新最新仿真结果。
4. **ADE L / Test Editor 工具栏 MOS 按钮**：精准识别真实 ADE L 窗口（不会误挂载到 CIW），一键读取最新 psf/dcOpInfo.info。
5. **主报告窗口顶部历史直连栏**：内置 ADE History 下拉框与 Load ADE/Maestro History 按钮，无需关闭窗口即可自由切换历史或刷新最新结果。

![Virtuoso ADE Assembler (Maestro) 挂载 MOS 工具栏按钮实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_02_maestro_mos_button.png)

## 六、Virtuoso 6.1.7 实机效果全展示

### 1. 一键弹出自适应 MOS 工作区全表（多 Corner 自动聚合）

点击 Maestro 工具栏上的 MOS 按钮后，自动解析二进制 PSF 与 .rdb 数据库，在 Virtuoso 原生自适应窗口中呈现全部 Corner 的 27 颗 MOS 管（Nominal、FF_27、SS_27），包含 12 列完整工作点参数及顶部历史切换栏、筛选栏和底部操作按钮：

![Virtuoso 自适应 MOS 工作区报告窗口实拍（27 行全表）](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_03_report_table_all.png)

### 2. 单窗口一键筛选非饱和区异常管（Only FLAG）

点击 Only FLAG (region != 2)，表格瞬间从 27 行过滤出 4 条处于线性区（region = 1）的异常管（功率管 I_DUT.MPA 及 SS_27 下的误差放大器管 I_DUT.I_EA.M6），无需切换弹窗，上方统计条实时更新为 Showing 4 / 27 rows：

![点击 Only FLAG 即时筛选出 4 条异常工作区器件实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_04_report_only_flag.png)

### 3. 跨层级原理图一键定位高亮与原理图 MOS 按钮联动

选中异常行 I_DUT.I_EA.M6 点击底部 Open / Highlight selected，工具自动从顶层 Testbench 逐级下钻打开误差放大器子原理图并高亮选中 M6（画布白色高亮框 + 左下角 Property Editor 即时显示 n33 尺寸参数）；同时原理图左上角也自动挂载了独立的 MOS 工具栏按钮：

![跨层级原理图高亮 M6 与原理图 MOS 按钮实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_05_schematic_highlight.png)

### 4. 3.3V Bandgap 3-Corner DC 签核与窗口自适应缩放实拍

对 3.3V Bandgap 电路（17 颗 MOS 管）运行 TT 27C 3.3V、FF -40C 3.63V、SS 125C 2.97V 三个 PVT Corner 直流仿真（共 51 条记录），并将窗口缩放到紧凑的 840 x 500 尺寸验证响应式布局——可见全部按钮、筛选下拉框与数据表同步自适应收缩，无任何裁切；一键筛选出 6 条 FLAG 均为启动支路预期管（MN_SU 线性区、MN_PULL 截止区），其余 15 颗核心与 OTA 管在三 Corner 下全部稳定处于饱和区（region == 2）：

![窗口缩至 840x500 自适应实拍：3-Corner Bandgap 51 行中筛出 6 条启动支路 FLAG](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_06_bandgap_3corner_adaptive.png)

### 5. v1.1.0 新特性实拍：自定义 NMOS/PMOS 裕量判断语句 + 黑名单过滤 + 内置 Help 菜单栏

在 3-Corner Bandgap 实测中，窗口顶部新增内置 Help 菜单栏（Quick Guide / WARN Rules / Custom Expr / Filters & CIW API），随时可点开查阅使用说明与表达式示例；同时使用 Exclude 栏一键屏蔽启动支路（MN_SU, MN_PULL），在 Custom Expr 中编写区分 NMOS 与 PMOS 正负号的自定义判断语句 `(nmos && vds - vdsat < 200e-3) || (pmos && vdsat - vds < 800e-3)` 并点击 FLAG + WARN，无需重跑仿真即可毫秒级筛出 11 条低裕量预警器件（所有数值统一 SI 科学计数法，Type 列自动标明 NMOS/PMOS）：

![Virtuoso v1.1.0 自定义 NMOS/PMOS 饱和裕量预警、黑名单过滤与 Help 菜单栏实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_07_margin_warn_exclude.png)

![Virtuoso 内置 Help 使用指导与 Custom Expr 语法速查窗口实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_08_help_guide.png)

## 七、输出文件与 region 数值速查

除原生自适应窗口外，每次解析还会自动输出 4 份文件（ADE 模式默认位于 /tmp/vbr_mos_ade_<design>_<history>/）：

- **mos_regions.csv**：原始表格数据，方便 Excel / Python 二次分析
- **mos_regions.json**：结构化 JSON，适合接入自动化回归脚本
- **mos_regions.html**：独立网页报告，默认预筛选非饱和区器件
- **mos_regions_summary.txt**：纯文本核查摘要

常见 Spectre region 数值含义（具体以所用 PDK 模型文档为准）：

- **region = 0**：截止区（Cutoff），工具标记为 FLAG
- **region = 1**：线性区 / 三极管区（Triode），工具标记为 FLAG
- **region = 2**：饱和区（Saturation），工具标记为 OK
- **region = 3**：亚阈值区（Subthreshold），工具标记为 FLAG
- **region = 4**：击穿区（Breakdown），工具标记为 FLAG

提示：FLAG 表示需要工程师结合电路意图重点复核（如 Bandgap 启动关断管处于 0 或 1、LDO 压差极限下功率管处于 1），并不直接等同于电路 Bug。

## 八、开源地址与总结

项目源码、双版本 SKILL 脚本、Python 解析后端与完整中文手册均已开源：

https://github.com/xiblack/virtuoso-mos-region-report

觉得有用的话欢迎在 GitHub 点个 Star，也欢迎 B 站一键三连、转发给一起调电路的小伙伴！
