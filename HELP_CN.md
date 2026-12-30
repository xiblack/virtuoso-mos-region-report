# Virtuoso MOS 工作区检查工具 — 中文使用说明与表达式编写指南

<!-- TOPIC:guide -->
====================================================================
一、快速上手与工具总览（Virtuoso MOS DC Region Report v1.1）
====================================================================

1. 工具定位
   本工具面向 Cadence Virtuoso（IC 6.1.7+）+ Spectre 模拟 IC 设计流程，
   在 DC 仿真完成后自动解析单次或多 Corner（PVT）直流工作点结果
   （自动兼容二进制 BINPSF 与 ASCII 格式的 dcOpInfo.info，并读取 .rdb
   还原真实 Corner 名称）。工具对原理图、ADE 设置和仿真库保持完全只读。

2. Spectre 仿真前提
   在 ADE 中勾选 DC -> Save DC Operating Point（等效网表语句）：
     dcOp dc
     dcOpInfo info what=oppoint where=rawfile
     saveOptions options save=allpub currents=all

3. 两种独立版本与入口
   [版本一：UI 按钮集成版]  versions/ui/virtuoso_mos_region_report_ui.il
     1) Maestro / ADE XL 工具栏点击 MOS 按钮 -> 加载当前选中/最新历史
     2) Data View -> History 右键菜单        -> MOS DC Region Report
     3) Schematic（顶层及子电路）工具栏 MOS   -> 自动匹配已打开 ADE 会话
     4) ADE L / Test Editor 工具栏 MOS 按钮  -> 读取最新 psf/dcOpInfo.info
     5) 报告窗口顶部 ADE History 下拉框      -> 一键切换历史并刷新全表

   [版本二：CIW 轻量版（零界面改动、无定时器、不占右键菜单）]
     load(".../versions/ciw/virtuoso_mos_region_report_ciw.il")
     VBRMOSRegionReportOpen()

4. Spectre MOS 工作区（region）数值与状态分级
   * region = 0（截止 Cutoff）       -> FLAG
   * region = 1（线性/三极管 Triode） -> FLAG
   * region = 2（饱和 Saturation）   -> OK（若触发饱和裕量预警则为 WARN）
   * region = 3（亚阈值 Subthreshold）-> FLAG
   * region = 4（击穿 Breakdown）    -> FLAG
   说明：表格所有电学列统一采用 SI 科学计数法（电压 V、电流 A、电导 S）。

5. 自动生成的 4 份报告文件（默认位于 /tmp/vbr_mos_ade_<design>_<history>/）
   * mos_regions.csv         - 完整数据表（可用 Excel / Python 二次分析）
   * mos_regions.json        - 结构化元数据与器件工作点 JSON
   * mos_regions.html        - 独立交互网页报告（含中文帮助与实时筛选）
   * mos_regions_summary.txt - 纯文本签核摘要

<!-- TOPIC:warn -->
====================================================================
二、饱和裕量预警规则（WARN Rule — 不区分 PMOS/NMOS，统一取绝对值）
====================================================================

1. 三级状态说明
   * FLAG : 硬性非饱和（Spectre region != 2）
   * WARN : 虽然处于饱和区（region == 2），但触发了当前饱和裕量预警规则
   * OK   : 处于饱和区（region == 2）且通过裕量检查

2. 为什么 WARN Rule 不区分 PMOS/NMOS，而是采用绝对值筛选？
   Spectre dcOpInfo 输出的直流工作点电压带有极性符号：
     - NMOS：Vds > 0，Vdsat > 0，Vgs > 0，Vth > 0（Ids > 0）
     - PMOS：Vds < 0，Vdsat < 0，Vgs < 0，Vth < 0（Ids < 0）
   为了不拆分两套规则、一套阈值同时筛查全芯片所有 NMOS 与 PMOS 管，
   所有内置 WARN Rule 均自动取绝对值（|Vds|、|Vdsat|、|Vgs|、|Vth|）
   计算裕量；表格中的 Vgs / Vds / Vth / Vdsat / Ids 仍保留 Spectre
   原始正负号，方便工程师核对极性。

3. 内置 5 种预警规则 + Custom 自定义模式（在 WARN Rule 下拉框选择）
   (1) |Vds|-|Vdsat|(V)   [默认规则，默认 < 5.000e-02，即 50mV]
       公式：abs(vds) - abs(vdsat)
       用途：最经典的饱和压降裕量检查，提前发现快掉出饱和区的器件。
   (2) |Vds|-|Vov|(V)     [默认 < 5.000e-02]
       公式：abs(vds) - (abs(vgs) - abs(vth))
       用途：按传统过驱动电压 Vov 评估漏源压降裕量。
   (3) |Vgs|-|Vth|(V)     [默认 < 5.000e-02]
       公式：abs(vgs) - abs(vth)
       用途：检查过驱动电压，预警过于靠近亚阈值/弱反型的器件。
   (4) |Vds|/|Vdsat|      [默认 < 1.200e+00]
       公式：abs(vds) / abs(vdsat)
       用途：饱和比值检查，非常适合低压工艺与 Cascode 堆叠结构。
   (5) gm/Id(1/V)         [默认 > 2.000e+01]
       公式：abs(gmoverid)
       用途：跨导效率检查（如预警过深弱反型或过强反型器件）。
   (6) Custom
       用途：在右侧 Custom Expr 中输入任意自定义数值或布尔判断表达式。

4. 比较符（Op）与阈值（Thresh）写法
   * Op 支持：< 、<= 、> 、>=
   * Thresh 统一采用 SI 国际单位（电压单位为 V），支持小数或科学计数法：
       50mV  可填：0.05   或 50e-3  或 5.000e-02
       150mV 可填：0.15   或 150e-3 或 1.500e-01
       比值  可填：1.2    或 1.5
   修改 WARN Rule / Op / Thresh / Custom Expr 后，Virtuoso 表格会毫秒级
   实时重算全部器件的 Margin(V) 与 Status，无需重跑 Spectre 或 Python。

<!-- TOPIC:expr -->
====================================================================
三、自定义表达式（Custom Expr）编写教程与关键字详解
====================================================================

在 Custom Expr 输入框输入任意表达式并回车（或点击 Apply），WARN Rule
会自动切换到 Custom 模式并实时生效。表达式内置 AST 安全白名单校验，
不会执行任何危险系统调用；若语法有误，状态栏会显示 Custom [invalid expr]
且不会误报 WARN。

--------------------------------------------------------------------
1. 两类表达式写法（工具自动识别）
--------------------------------------------------------------------
[写法 A：数值型表达式]（不含 <、>、==、&&、|| 等比较/逻辑符）
  - 表达式计算出的数值会直接显示在表格的 Margin(V) 列；
  - 再结合左侧的 Op（< / <= / > / >=）和 Thresh 决定是否触发 WARN。
  示例：
    |vds| - 1.2*|vdsat|      （配合 Op = < ，Thresh = 50e-3）
    |vdsat|                  （配合 Op = < ，Thresh = 0.15）
    |vds| / |vdsat|          （配合 Op = < ，Thresh = 1.5）
    gm / gds                 （本征增益检查，配合 Op = < ，Thresh = 20）

[写法 B：布尔判断型表达式]（包含 <、<=、>、>=、==、!=、&&、|| 等）
  - 表达式直接返回真/假；对 region == 2 的器件，表达式为真即标 WARN；
  - 此时不再使用左侧 Op 与 Thresh，Margin(V) 列继续显示 |Vds|-|Vdsat|。
  示例：
    |vds| - |vdsat| < 100e-3 || |vds|/|vdsat| < 1.25
    |vds| < 1.2*|vdsat| + 50e-3
    margin < 100e-3 && gmoverid > 12
    |vgs| - |vth| < 50e-3

--------------------------------------------------------------------
2. 全部可用关键字速查表（大小写不敏感，全部为 SI 国际单位）
--------------------------------------------------------------------
(1) 原始 Spectre 工作点参数（保留原正负号：NMOS 为正，PMOS 为负）
    * vds       : 漏源电压 Vds（单位：V）   -> 筛选建议写 |vds| 或 abs(vds)
    * vdsat     : 饱和压降 Vdsat（单位：V） -> 筛选建议写 |vdsat| 或 abs(vdsat)
    * vgs       : 栅源电压 Vgs（单位：V）   -> 筛选建议写 |vgs| 或 abs(vgs)
    * vth       : 阈值电压 Vth（单位：V）   -> 筛选建议写 |vth| 或 abs(vth)
    * ids / id  : 漏极电流 Ids（单位：A）   -> 筛选建议写 |ids| 或 abs(ids)

(2) 预计算绝对值/常用衍生关键字（已自动取绝对值，NMOS 与 PMOS 统一为正）
    * vds_eff   : 等于 |vds|（单位：V）
    * vdsat_eff : 等于 |vdsat|（单位：V）
    * vgs_eff   : 等于 |vgs|（单位：V）
    * vth_eff   : 等于 |vth|（单位：V）
    * margin    : 等于 |vds| - |vdsat|（饱和压降裕量，单位：V）
    * ratio     : 等于 |vds| / |vdsat|（饱和比值，无量纲）
    * vov       : 等于 |vgs| - |vth|（过驱动电压，单位：V）

(3) 小信号与其他关键字
    * gm        : 跨导 gm（单位：S）
    * gds       : 输出电导 gds（单位：S，本征增益可写 gm / gds）
    * gmoverid  : 跨导效率 |gm / Id|（单位：1/V）
    * region    : Spectre 工作区整数（0 / 1 / 2 / 3 / 4）
    * thresh    : 当前 Thresh 输入框里的阈值数值

--------------------------------------------------------------------
3. 支持的运算符与函数
--------------------------------------------------------------------
  * 算术运算 : +   -   *   /   **（乘方）   ( )（括号）
  * 绝对值   : |x|（竖线简写，如 |vds|、|vdsat|）或 abs(x)
  * 数学函数 : min(a, b)   max(a, b)   sqrt(x)
  * 比较运算 : <   <=   >   >=   ==   !=
  * 逻辑运算 : && 或 and（并且）   || 或 or（或者）   ! 或 not（取反）

--------------------------------------------------------------------
4. 常见避坑指南（必看）
--------------------------------------------------------------------
  1) 一定要用绝对值（|vds| / |vdsat| 或 margin / ratio）：
     切勿直接写 vds - vdsat < 0.05，因为 PMOS 的 vds 和 vdsat 均为负数，
     直接相减会导致 PMOS 符号颠倒！请写：
       |vds| - |vdsat| < 0.05   或   margin < 0.05
  2) 单位统一为 SI 国际单位（电压 V、电流 A）：
     50mV 必须写成 0.05 或 50e-3（不要写 50）；1uA 写成 1e-6。
  3) 多条件组合请加括号明确优先级，例如：
     (margin < 0.1) && (|ids| > 1e-6)
     (|vds| - |vdsat| < 80e-3) || (|vds| / |vdsat| < 1.25)

<!-- TOPIC:filter -->
====================================================================
四、白名单 / 黑名单过滤与 CIW / 命令行速查
====================================================================

1. Include（白名单）与 Exclude（黑名单）
   * 均支持多个关键字，用逗号(,)、分号(;)或空格分隔，大小写不敏感。
   * Include（白名单）：只显示层次/器件名包含任意关键字的器件。
       示例：I_EA, I_BGR
   * Exclude（黑名单）：屏蔽预期非饱和器件（数字、开关、启动管等）。
       示例：I_DIG, MN_SU, MN_PULL, SW_
   * 快捷按钮：
       FLAG + WARN : 一键只看非饱和（FLAG）与低裕量预警（WARN）器件
       Only FLAG   : 一键只看硬性非饱和（region != 2）器件
       Reset       : 清空全部筛选并恢复默认 |Vds|-|Vdsat| < 5.000e-02

2. 表格排序与跨层级原理图高亮
   * 点击表格任意列头即可升序/降序排序。
   * 选中任意一行点击底部 Open / Highlight selected，自动从当前 Testbench
     逐级下钻打开最深层原理图并高亮选中该 MOS 管。
   * Minimize 隐藏窗口并保留当前数据与筛选条件；Maximize / Restore 缩放。

3. CIW SKILL 常用命令（CIW 版与 UI 版均可用）
   VBRMOSRegionReportOpen()                   ; 自动加载当前 ADE/Maestro/ADE L
   VBRMOSRegionReportFromADE()                ; 加载当前选中 ADE XL/Maestro 历史
   VBRMOSRegionReportFromADE(sess histName)   ; 加载指定会话与历史
   VBRMOSRegionReport(dcopInfo outDir)        ; 解析单个 dcOpInfo.info
   VBRMOSRegionReportShowTable(outDir)        ; 打开已有 mos_regions.csv
   VBRMOSRegionSetMarginRule(rule op val [expr])
     例：VBRMOSRegionSetMarginRule("|Vds|-|Vdsat|(V)" "<" 0.1)
     例：VBRMOSRegionSetMarginRule("Custom" "<" 0.05 "|vds| - 1.2*|vdsat|")
   VBRMOSRegionReportOpenPath("I_DUT.I_EA.M6"); 跨层级打开原理图并高亮器件
   VBRMOSRegionReportShowHidden()             ; 恢复最小化报告窗口
   VBRMOSRegionReportShowHelp("expr")         ; 打开内置帮助窗口（可指定主题）

4. 独立 Python 命令行用法（无需启动 Virtuoso）
   python3 scripts/report_mos_regions.py \
     --history-dir /path/to/results/maestro/Interactive.0 \
     --rdb /path/to/results/maestro/Interactive.0.rdb \
     --exclude "I_DIG,MN_SU,MN_PULL" \
     --margin-expr "|vds| - 1.2*|vdsat|" --margin-val 0.05 \
     -o /tmp/mos_report
