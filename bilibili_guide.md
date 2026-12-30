# 告别手点查管！Virtuoso MOS 工作区与饱和裕量一键检查工具 v1.1.2 发布（IC 6.1.7 实机全测评）

做模拟 IC 设计的同学一定深有体会：每次跑完多 Corner PVT 直流仿真，为了确认电路里所有 MOS 管不仅待在饱和区（region == 2），还要留足饱和裕量（|Vds| - |Vdsat| 不贴边），往往不得不一层层点进子电路、一个个切换 Corner 逐管核对——既耗时又容易漏管。

为了彻底解决这个痛点，我基于 Cadence Virtuoso SKILL + Python 封装了一套开源的 MOS 工作区与饱和裕量检查工具 virtuoso-mos-region-report（最新已更新至 v1.1.2），并在 Virtuoso IC 6.1.7 + Spectre 环境下完成了多电路实机验证：

> GitHub 开源地址：https://github.com/xiblack/virtuoso-mos-region-report
> 最新 Release（v1.1.2）：https://github.com/xiblack/virtuoso-mos-region-report/releases/tag/v1.1.2
> 中文使用与表达式指南：https://github.com/xiblack/virtuoso-mos-region-report/blob/main/HELP_CN.md

最新版 v1.1.2 在原有双版本（CIW 轻量版 / UI 按钮集成版）和多 Corner 一键检查基础上，新增了三大流片签核级特性：可自定义饱和裕量预警（统一绝对值筛选 + 统一 SI 科学计数法）、模块白名单/黑名单过滤（Include / Exclude），以及内置中英双语 Help 菜单栏与帮助窗口（彻底解决 LC_ALL=C 下 Virtuoso 中文乱码问题）。

## 一、核心特性与 v1.1.2 升级亮点

- 【双版本按需选择】CIW 轻量版（零界面改动、无后台定时器、不占右键菜单）与 UI 按钮集成版（自动在 Maestro / ADE XL / ADE L / 原理图挂载独立 MOS 按钮并注册 History 右键菜单），共享同一套 Python 解析后端与自适应窗口。
- 【自动兼容二进制与 ASCII PSF】自动识别 ADE XL / Maestro 默认输出的二进制 BINPSF 并透明调用 Cadence psf 转换解析，已兼容 psf 末尾小数点浮点格式（如 143068.）、NaN、Inf 与顶层无层级空字段 CSV。
- 【多 Corner 自动聚合与 .rdb 映射】递归扫描历史目录下全部 Corner，读取 .rdb SQLite 数据库还原 Nominal、FF_27、SS_27 等真实名称，并兼容只读运行历史（*.RO）。
- 【可自定义饱和裕量预警（WARN，不区分 PMOS/NMOS 统一绝对值筛选）】除硬性 FLAG（region != 2）外，针对 Spectre 中 NMOS 为正、PMOS 为负的属性符号特点，所有内置 WARN Rule 均自动采用绝对值（|Vds|-|Vdsat|、|Vds|-|Vov|、|Vgs|-|Vth|、|Vds|/|Vdsat|、|gm/Id|）统一筛选，一套规则即可覆盖全芯片 NMOS 与 PMOS（表格本身保留 Spectre 原始正负号）；全表电学列统一采用 SI 科学计数法，并支持 Custom Expr 自由编写数值或布尔表达式，毫秒级实时重算无需重跑仿真。
- 【模块白名单 / 黑名单过滤（Include / Exclude）】支持逗号/分号/空格分隔多关键字（大小写不敏感），可一键屏蔽数字电路、启动管、开关管等预期非饱和器件（如 Exclude 填 I_DIG, MN_SU, MN_PULL），配合 FLAG + WARN 快捷按钮直击真实隐患。
- 【内置 Help 菜单栏与中英双语帮助窗口】报告窗口顶部新增 Help 菜单栏（Quick Guide / WARN Rules / Custom Expr / Filters & CIW API），通过独立 GTK3/Pango 窗口读取 HELP_CN.md 呈现高清可复制中文教程（即使 Virtuoso 运行在 LC_ALL=C 下也零乱码），支持一键切换中英文。
- 【跨层级原理图一键高亮与全自适应缩放】选中表格任意行点击 Open / Highlight selected，自动逐级下钻打开最深层原理图并高亮选中目标 MOS 管；窗口基于 IC 6.1.7 原生 hiCreateLayoutForm 弹性盒布局，任意缩放不裁切。

## 二、两个版本怎么选？

### 版本一：CIW 轻量版（零 UI 侵入）

- 脚本路径：versions/ciw/virtuoso_mos_region_report_ciw.il
- 特点：仅在 CIW 中 load 即可使用，不修改任何工具栏，不覆盖 axlGetDataViewHistoryUserMenu，无任何后台定时器。
- 适合人群：公司环境规范严格、已有自定义 ~/.cdsinit 菜单、担心钩子冲突或按需调用的工程师。

### 版本二：UI 按钮集成版（鼠标一键直达）

- 脚本路径：versions/ui/virtuoso_mos_region_report_ui.il
- 特点：自动在 Maestro / ADE XL / ADE L / Schematic（顶层与子电路）顶部挂载独立 MOS 按钮，并在 Data View -> History 右键菜单添加 MOS DC Region Report 与 Help 入口，可写入 ~/.cdsinit 开机自动加载。
- 适合人群：日常高频调电路、跑多 Corner 迭代回归、追求仿真完鼠标一点直达的工程师。

## 三、30 秒部署准备

环境要求：Cadence Virtuoso（已实测 IC 6.1.7-64b + Spectre MMSIM 15.1）、Python 3.6+（仅依赖标准库，无需安装第三方包），并在 ADE 中勾选 DC -> Save DC Operating Point。

推荐将解析后端、中文帮助脚本与 HELP_CN.md 同步到用户本地目录 ~/.vbr_mos_region_report/（可彻底避免容器共享挂载缓存导致的找不到文件问题）：

```text
mkdir -p ~/.vbr_mos_region_report/scripts ~/.vbr_mos_region_report/assets
cp -f scripts/report_mos_regions.py ~/.vbr_mos_region_report/scripts/
cp -f scripts/watch_dc_report.py ~/.vbr_mos_region_report/scripts/
cp -f scripts/help_viewer_cn.py ~/.vbr_mos_region_report/scripts/
cp -f assets/mos_region.xpm ~/.vbr_mos_region_report/assets/
cp -f HELP_CN.md ~/.vbr_mos_region_report/HELP_CN.md
```

## 四、两个版本使用指导与实机效果

### 1. CIW 轻量版：两行命令即开即用

```text
load("/path/to/versions/ciw/virtuoso_mos_region_report_ciw.il")
VBRMOSRegionReportOpen()
```

![图 1：Virtuoso CIW 加载 CIW 轻量版实拍（零界面改动，直接打印命令速查）](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_01_ciw_edition.png)

*图 1：Virtuoso CIW 加载 CIW 轻量版实拍（零界面改动，直接打印命令速查）*

常用 CIW 进阶命令（CIW 版与 UI 版均通用）：

```text
;; 自动加载当前 ADE XL / Maestro 选中历史，或指定会话与历史名
VBRMOSRegionReportFromADE()
VBRMOSRegionReportFromADE("<adeSession>" "Interactive.0")

;; 一行设置自定义饱和裕量预警规则（SI 单位，统一绝对值）
VBRMOSRegionSetMarginRule("|Vds|-|Vdsat|(V)" "<" 0.1)
VBRMOSRegionSetMarginRule("|Vds|/|Vdsat|" "<" 1.5)
VBRMOSRegionSetMarginRule("Custom" "<" 0.05 "|vds| - 1.2*|vdsat|")

;; 打开中文帮助窗口 / 按路径高亮原理图 MOS 管 / 恢复最小化窗口
VBRMOSRegionReportShowHelp("expr")
VBRMOSRegionReportOpenPath("I_DUT.I_EA.M6")
VBRMOSRegionReportShowHidden()
```

### 2. UI 按钮集成版：五大入口一键直达

```text
load("/path/to/versions/ui/virtuoso_mos_region_report_ui.il")
```

加载后，Maestro / ADE XL / ADE L / 原理图顶部均会自动挂载独立的 MOS 工具栏按钮，同时 Data View -> History 右键菜单也可直接调用：

![图 2：Virtuoso ADE Assembler (Maestro) 顶部自动挂载独立 MOS 工具栏按钮实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_02_maestro_mos_button.png)

*图 2：Virtuoso ADE Assembler (Maestro) 顶部自动挂载独立 MOS 工具栏按钮实拍*

### 3. 多 Corner 自动聚合全表 + 一键筛选 Only FLAG

点击 Maestro 工具栏上的 MOS 按钮后，自动解析二进制 PSF 与 .rdb 数据库，在 Virtuoso 原生自适应窗口中汇总全部 Corner 的 MOS 工作点参数：

![图 3：一键弹出多 Corner 自适应 MOS 工作区报告窗口实拍（Nominal / FF_27 / SS_27）](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_03_report_table_all.png)

*图 3：一键弹出多 Corner 自适应 MOS 工作区报告窗口实拍（Nominal / FF_27 / SS_27）*

点击 Only FLAG，表格瞬间从 27 行过滤出 4 条处于线性区（region = 1）的异常管（功率管 I_DUT.MPA 及 SS_27 下的误差放大器管 I_DUT.I_EA.M6），统计条实时更新：

![图 4：一键筛选 Only FLAG（region != 2）瞬间定位线性区异常管实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_04_report_only_flag.png)

*图 4：一键筛选 Only FLAG（region != 2）瞬间定位线性区异常管实拍*

### 4. 跨层级原理图一键定位高亮 & 窗口自适应缩放

选中异常行 I_DUT.I_EA.M6 点击底部 Open / Highlight selected，工具自动从顶层 Testbench 逐级下钻打开误差放大器子原理图并高亮选中 M6，同时原理图左上角也自动挂载了 MOS 按钮：

![图 5：跨层级原理图一键下钻高亮目标管 M6 + 原理图顶部 MOS 按钮联动实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_05_schematic_highlight.png)

*图 5：跨层级原理图一键下钻高亮目标管 M6 + 原理图顶部 MOS 按钮联动实拍*

在 3-Corner Bandgap（51 行）实测中将窗口缩放到紧凑的 840x500 尺寸，所有按钮、筛选栏与数据表同步自适应缩放，无任何裁切：

![图 6：3-Corner Bandgap（51 行）窗口缩至 840x500 响应式自适应缩放实拍](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_06_bandgap_3corner_adaptive.png)

*图 6：3-Corner Bandgap（51 行）窗口缩至 840x500 响应式自适应缩放实拍*

## 五、v1.1.2 四大核心新功能详解与实机截图

### 新功能 1：内置饱和裕量预警规则（WARN Rule，不区分 PMOS/NMOS 统一绝对值筛选 + 科学计数法）

在真实流片签核中，仅检查 region == 2 往往不够——某些 MOS 管虽然勉强还在饱和区，但 |Vds| - |Vdsat| 仅剩十几毫伏，稍微叠加失配或温漂就会掉入线性区。

考虑到 Spectre 的 dcOpInfo 对 NMOS 输出正电压、对 PMOS 输出负电压，新版本在工具栏新增了独立的 WARN Rule / Op / Thresh 控制行，所有内置预设统一取绝对值筛选，一套规则即可同时覆盖全芯片的 NMOS 与 PMOS 管；表格全列统一采用 SI 科学计数法（单位 V / A / S），并完整保留 Spectre 原始正负号便于核查：

| 内置 WARN Rule | 默认条件 | 计算公式（统一绝对值） | 典型工程用途 |
| --- | --- | --- | --- |
| \|Vds\|-\|Vdsat\|(V) | < 5.000e-02 | abs(vds) - abs(vdsat) | 最经典的饱和压降裕量预警（默认 50mV） |
| \|Vds\|-\|Vov\|(V) | < 5.000e-02 | abs(vds) - (abs(vgs) - abs(vth)) | 按过驱动电压 Vov 评估漏源压降裕量 |
| \|Vgs\|-\|Vth\|(V) | < 5.000e-02 | abs(vgs) - abs(vth) | 预警逼近亚阈值 / 弱反型的器件 |
| \|Vds\|/\|Vdsat\| | < 1.200e+00 | abs(vds) / abs(vdsat) | 低压工艺与 Cascode 堆叠饱和比值检查 |
| gm/Id(1/V) | > 2.000e+01 | abs(gmoverid) | 跨导效率检查（防过深弱反型或功耗异常） |
| Custom | 自定义表达式 | 由右侧 Custom Expr 决定 | 自由组合多条件、自定义系数或本征增益检查 |

如下图所示，在 3-Corner Bandgap（51 行）中选择默认规则 |Vds|-|Vdsat|(V)，将阈值改为 2.000e-01（200mV）并点击 FLAG + WARN，无需重跑仿真即可毫秒级同时标出 6 条硬性非饱和 FLAG（启动管 MN_SU / MN_PULL）与 4 条低裕量 WARN（FF 与 TT 下的 I_BGR.MN1 / MN2，Margin 分别为 1.282e-01 V 与 1.815e-01 V）：

![图 7：新功能 1 实拍 — 内置 |Vds|-|Vdsat|(V) < 2.000e-01 预设 + FLAG+WARN 同时定位非饱和与低裕量管](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_09_builtin_warn_rule.png)

*图 7：新功能 1 实拍 — 内置 |Vds|-|Vdsat|(V) < 2.000e-01 预设 + FLAG+WARN 同时定位非饱和与低裕量管*

### 新功能 2：模块白名单 / 黑名单精准过滤（Include / Exclude）

实际芯片顶层通常包含数字模块、开关管、启动支路等预期工作在截止/线性区的器件，以前很容易刷屏淹没真正的核心模拟隐患。新版内置实时 Include（白名单）与 Exclude（黑名单）输入框，支持逗号、分号或空格分隔多关键字（大小写不敏感）。

如下图所示，输入 Include = MP、Exclude = MP_SU，瞬间从 51 行中精准聚焦到 24 条核心 PMOS 器件；同时可以看到即使 PMOS 的 Vds（-1.002e+00）和 Vdsat（-2.580e-01）都是负数，工具也会自动按绝对值算出正向裕量 Margin(V) = 7.443e-01，并在阈值 8.000e-01 下准确标出 7 条 WARN：

![图 8：新功能 2 实拍 — Include 白名单(MP) + Exclude 黑名单(MP_SU) 组合过滤，PMOS 负电压自动按绝对值计算 Margin(V)](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_10_include_exclude_filter.png)

*图 8：新功能 2 实拍 — Include 白名单(MP) + Exclude 黑名单(MP_SU) 组合过滤，PMOS 负电压自动按绝对值计算 Margin(V)*

### 新功能 3：Custom Expr 自定义判断语句与全部关键字速查

当内置预设仍无法满足特定签核标准时，可直接在 Custom Expr 输入框编写自定义表达式（输入后自动切到 Custom 模式，内置 AST 白名单安全校验，语法错误提示 Custom [invalid expr] 且绝不误报）：

- 【写法 A：数值型表达式】（不含 <、>、==、&&、||）：计算结果直接更新到 Margin(V) 列，再与左侧 Op + Thresh 比较触发 WARN。例如：|vds| - 1.2*|vdsat|（配合 Op = <，Thresh = 50e-3）、|vdsat|（配合 < 0.15）、gm / gds（本征增益 < 20）。
- 【写法 B：布尔判断型表达式】（含 <、<=、>、>=、==、!=、&&、||）：对 region == 2 器件条件为真直接触发 WARN（不再使用 Op / Thresh）。例如：|vds| - |vdsat| < 0.2 || |vds|/|vdsat| < 2.2、margin < 0.1 && gmoverid > 12。

| 关键字分类 | 可用关键字（大小写不敏感） | 含义与 SI 国际单位 |
| --- | --- | --- |
| 原始 Spectre 参数 | vds, vdsat, vgs, vth, ids (别名 id) | 保留原正负号（NMOS 为正、PMOS 为负，单位 V / A），筛选建议套 \|...\| 或 abs() |
| 预计算绝对值量 | vds_eff, vdsat_eff, vgs_eff, vth_eff | 自动取绝对值（\|vds\| / \|vdsat\| / \|vgs\| / \|vth\|，单位 V），NMOS/PMOS 统一为正 |
| 常用裕量衍生量 | margin, ratio, vov | margin=\|vds\|-\|vdsat\| (V)；ratio=\|vds\|/\|vdsat\|；vov=\|vgs\|-\|vth\| (V) |
| 小信号与其他 | gm, gds, gmoverid, region, thresh | 跨导 (S)、输出电导 (S)、\|gm/Id\| (1/V)、工作区整数、当前 Thresh 阈值 |
| 运算符与函数 | + - * / ** \|x\| abs min max sqrt && \|\| ! | 支持竖线绝对值 \|x\|、Python 风格 and/or/not 及 C 风格 &&/\|\|/! |

> 避坑提醒：
> 1. 编写自定义条件时请务必用绝对值（如 |vds| - |vdsat| < 0.05 或 margin < 0.05），切勿直接写 vds - vdsat < 0.05，否则 PMOS 负电压会导致符号颠倒。
> 2. 电压单位统一为 SI 国际单位 V，50mV 请写 0.05 或 50e-3（不要写 50）。

如下图所示，屏蔽启动管（Exclude: MN_SU, MN_PULL）后，在 Custom Expr 中填入布尔组合表达式 |vds| - |vdsat| < 0.2 || |vds|/|vdsat| < 2.2 并点击 FLAG + WARN，单条统一绝对值规则立刻同时检出 9 条低裕量器件（同时覆盖 PMOS 管 I_BGR.MP_SU 与 NMOS 管 I_BGR.MN1/MN2）：

![图 9：新功能 3 实拍 — Custom Expr 统一绝对值布尔表达式 + Exclude 屏蔽启动管，单条规则同时检出 PMOS 与 NMOS 预警](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_07_margin_warn_exclude.png)

*图 9：新功能 3 实拍 — Custom Expr 统一绝对值布尔表达式 + Exclude 屏蔽启动管，单条规则同时检出 PMOS 与 NMOS 预警*

### 新功能 4：顶部 Help 菜单栏与高清中英双语帮助窗口（零乱码）

为了方便工程师在 Virtuoso 界面里随时查阅表达式写法与关键字定义，我们在报告窗口最顶部新增了内置 Help 菜单栏（Quick Guide / WARN Rules / Custom Expr / Filters & CIW API），同时在 ADE History 右键菜单与独立 HTML 报告中也加入了对应入口。

针对 Cadence IC 6.1.7 默认运行在 LC_ALL=C 下原生文本框中文易乱码的问题，v1.1.2 专门配套了独立 GTK3/Pango 中文帮助窗口（scripts/help_viewer_cn.py），动态读取仓库中的 HELP_CN.md，在 Virtuoso 内点击按钮即可呼出 4 标签页高清中文教程（支持直接选中复制表达式示例与一键切换中英文），实机效果如下：

![图 10：新功能 4 实拍 — 顶部 Help 菜单栏一键呼出 GTK3 高清中文帮助窗口（4 标签页 + 表达式/关键字速查，零乱码）](https://cdn.jsdelivr.net/gh/xiblack/virtuoso-mos-region-report@main/docs_images/real_08_help_guide.png)

*图 10：新功能 4 实拍 — 顶部 Help 菜单栏一键呼出 GTK3 高清中文帮助窗口（4 标签页 + 表达式/关键字速查，零乱码）*

## 六、独立命令行解析与输出文件

无需打开 Virtuoso，也可直接用 Python 命令行批量解析多 Corner 历史目录并生成交互式 HTML（内置中文 Help 面板）、CSV、JSON 与纯文本摘要：

```text
python3 scripts/report_mos_regions.py \
  --history-dir /path/to/results/maestro/Interactive.0 \
  --rdb /path/to/results/maestro/Interactive.0.rdb \
  --exclude "I_DIG,MN_SU,MN_PULL" \
  --margin-expr "|vds| - 1.2*|vdsat|" --margin-val 0.05 \
  -o /tmp/mos_report
```

- mos_regions.csv：完整原始数据表，方便 Excel / Python 二次分析。
- mos_regions.json：结构化元数据与器件工作点，适合接入回归脚本。
- mos_regions.html：独立交互网页报告，内置中文使用说明与实时规则重算。
- mos_regions_summary.txt：纯文本签核摘要。

## 七、开源地址与总结

全部双版本 SKILL 脚本、Python 解析后端、GTK3 中文帮助窗口、HELP_CN.md 与完整使用手册均已开源并发布 v1.1.2：

> GitHub：https://github.com/xiblack/virtuoso-mos-region-report
> Release v1.1.2：https://github.com/xiblack/virtuoso-mos-region-report/releases/tag/v1.1.2

觉得好用的话欢迎在 GitHub 点个 Star，也欢迎 B 站一键三连、转发给一起调电路的小伙伴！
