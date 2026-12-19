# Laura App 矩阵总账（已做 DONE + 待做 TODO）

> **多电脑 / 多 AI 协同规范（Single Source of Truth）**
> 1. **开工前必查**：任何电脑上的 AI（Gemini / Claude / Codex）立项或写代码前，必须先拉取本文件核对 **「已做清单」** 与 **「待做清单」**，**严禁重复做已占赛道**。
> 2. **认领机制**：开始制作某个 TODO 项时，先将对应行状态改为 `IN_PROGRESS (<电脑/AI标识>, YYYY-MM-DD)` 并推送到本仓库，防止多机撞车。
> 3. **仓库分工**：
>    - `noobclaw/laura`：历史工具 App、旧版 `#1`–`#10` 源码、Skills 与本协同总表。
>    - `noobclaw/laura_12_18`（Public，12/12 CI 签名密钥已配齐）：**`#11` 起所有新工具 App 的统一开发与云端出包仓库**。
> 4. **发布红线**：
>    - Google Play **严禁再往个人开发者账号上传新 App**，所有 Android 包统一留待**公司开发者账号**直发正式版。
>    - 严守性价比一次性买断策略（零订阅、零广告、纯离线、永远明显低于美區主力竞品）。
>
> **最后更新**：2026-12-18

---

## 一、已做清单（DONE — 严禁重复开发）

### 1A. 新一代高客单双端工具 App（`#1`–`#10`，全部已上线 Apple App Store ✅）

| 编号 | 状态 | App 名称 | Bundle ID | 赛道 / 关键词 | 核心能力 | 定价 (USD) | ASC App ID | 仓库分支 (`noobclaw/laura`) | Android 状态 |
|---|---|---|---|---|---|---|---|---|---|
| `#1` | `[DONE / 已上线]` | **PipeRule** | `com.laura.piperule` | 管道弯管下料 | 分数英寸偏移/马鞍弯管、管件扣除与 PDF 下料单 | `$14.99` | `6846380476` | `app/piperule` | 待公司号重构包名重发 |
| `#2` | `[DONE / 已上线]` | **PoolDose** | `com.laura.pooldose` | 泳池水质化学 | 氯/pH/碱度/CYA/LSI 配比计算与加药日志 | `$14.99` | `6846626291` | `app/pooldose` | 待公司号重构包名重发 |
| `#3` | `[DONE / 已上线]` | **KilnKeep** | `com.laura.kilnkeep` | 陶艺与釉料 | 胚体追踪、泥料收缩/釉料缩放与 SHA-256 ZIP 照片备份 | `$19.99` | `6846914262` | `app/kilnkeep` | 待公司号重构包名重发 |
| `#4` | `[DONE / 已上线]` | **FrameCut** | `com.laura.framecut` | 木工楼梯椽子 | 楼梯斜梁 IRC 校核、椽子鸟口切口、改版 Diff 与 PDF | `$19.99` | `6847133609` | `app/framecut` | 待公司号重构包名重发 |
| `#5` | `[DONE / 已上线]` | **SpeedCut** | `com.laura.speedcut` | CNC 转速螺纹 | 铣/钻/车 RPM/IPM/马力、UN/公制/NPT 丝锥表与配方卡 | `$12.99` | `6847138885` | `app/speedcut` | 待公司号重构包名重发 |
| `#6` | `[DONE / 已上线]` | **VoltRun** | `com.laura.voltrun` | 电工线管 NEC | 偏移/马鞍弯管、穿线率、310.16 载流量与压降零广告工单 | `$14.99` | `6847144690` | `app/voltrun` | 待公司号重构包名重发 |
| `#7` | `[DONE / 已上线]` | **BendSheet** | `com.laura.bendsheet` | 钣金展开 DXF | 1/16"↔mm 无损切换、实测反算 K 因子、分图层 DXF+PDF | `$19.99` | `6847624042` | `app/bendsheet` | 待公司号首提正式版 |
| `#8` | `[DONE / 已上线]` | **QuiltCut** | `com.laura.quiltcut` | 拼布裁剪规划 | 混拼+中心图案布算料、WOF 条裁、裁错余料重算与 PDF | `$14.99` | `6847626500` | `app/quiltcut` | 待公司号首提正式版 |
| `#9` | `[DONE / 已上线]` | **ReefLedger** | `com.laura.reefledger` | 海水珊瑚缸 | 零账号多缸同屏、硬件卡片、批量防重录入、趋势图与备份 | `$12.99` | `6847629850` | `app/reefledger` | 待公司号首提正式版 |
| `#10` | `[DONE / 已上线]` | **DeckTakeoff** | `com.laura.decktakeoff` | 露台算量报价 | 面板/托梁/2x10 梁/立柱全清单、本地单价、改版 Diff 与 PDF | `$19.99` | `6847633543` | `app/decktakeoff` | 待公司号首提正式版 |

### 1B. 账号既有已上线工具 App（15 款，已占赛道不可重复）

| 编号 | 状态 | App 名称 | 赛道 | 主要能力 | 现定价 (USD) | 历史数据参考 |
|---|---|---|---|---|---|---|
| `L01` | `[DONE / 已上线]` | **PixelLift: AI Photo Upscaler** | AI 照片放大 | 本地 CoreML AI 图像超分无损放大与人像修复 | `$9.99` | 23 笔 / `$170`（主力爆款） |
| `L02` | `[DONE / 已上线]` | **AutoSnore: Snore Recorder** | 睡眠打鼾监测 | 离线夜间打鼾自动录制与鼾声强度趋势统计 | `$7.99` | 5 笔 / `$20.50` |
| `L03` | `[DONE / 已上线]` | **Lathewise: CNC Lathe Calc** | CNC 车床加工 | 车削转速/进给、螺纹/锥度参数计算 | `$8.99` | 3 笔 / 8 下载（**37.5% 转化**） |
| `L04` | `[DONE / 已上线]` | **Rootpass: Pipe Fitter Calc** | 管道焊工/管工 | 管道切割展开、焊口坡口与管件角度计算 | `$9.99` | 1 笔 / 10 下载（**10% 转化**） |
| `L05` | `[DONE / 已上线]` | **AstroPile: Astro Photo Stacker** | 深空天文摄影 | 多帧星空/星云照片本地堆栈降噪增强 | `$9.99` | 2 笔 / `$8.07` |
| `L06` | `[DONE / 已上线]` | **Remcard: FSRS Flashcards** | 记忆闪卡学习 | FSRS 间隔重复算法离线闪卡（对标 Anki） | `$9.99` | 1 笔 / `$5.44` |
| `L07` | `[DONE / 已上线]` | **GoldenScout: Golden Hour** | 户外摄影工具 | 黄金/蓝调时刻太阳方位角与拍摄窗口预测 | `$3.99` | 35 下载 |
| `L08` | `[DONE / 已上线]` | **PicWorks: Image Compressor** | 图片批量压缩 | 本地离线批量压缩、改尺寸与格式转换 | `$4.99` | 29 下载 |
| `L09` | `[DONE / 已上线]` | **Orbit: Satellite Pass Tracker** | 卫星过境追踪 | ISS 空间站与人造卫星过境预报及观测提醒 | `$3.99` | 20 下载 |
| `L10` | `[DONE / 已上线]` | **Accord: Perfume Formula Lab** | 调香配方实验 | 香精原料配比、稀释度换算与配方库管理 | `$9.99` | 15 下载 |
| `L11` | `[DONE / 已上线]` | **SiteStamp: GPS Geotag Camera** | 工程水印相机 | 自动加盖 GPS 经纬度/时间/地址/项目信息 | `$6.99` | 12 下载 |
| `L12` | `[DONE / 已上线]` | **Daybird: Days Until Countdown** | 倒数日/纪念日 | 日程倒计时与桌面小组件提醒 | `$1.99` | 10 下载 |
| `L13` | `[DONE / 已上线]` | **Groovelens: Drum Sheet & Tabs** | 爵士鼓谱练习 | 鼓谱/节奏型识谱与分轨节拍辅助 | `$9.99` | 9 下载 |
| `L14` | `[DONE / 已上线]` | **EchoJot: Offline Dictation** | 离线语音听写 | 端侧离线语音转文字与笔记整理 | `$4.99` | 7 下载 |
| `L15` | `[DONE / 已上线]` | **Spindle: NAS Music Player** | NAS 音乐播放 | 直连家庭 NAS/私有音频库的离线播放器 | `$9.99` | 6 下载 |

### 1C. 早期被拒 / 搁置工具 App（3 款 — 避坑记录）

| 编号 | 状态 | App 名称 | 赛道 | 备注 |
|---|---|---|---|---|
| `R01` | `[ARCHIVED / 被拒]` | **Draftbook: Novel Writing** | 小说写作 | 早期被拒，红海，暂不重做 |
| `R02` | `[ARCHIVED / 被拒]` | **Circuit Simulator: OhmBench** | 电路仿真 | 早期被拒 |
| `R03` | `[ARCHIVED / 被拒]` | **TuneBench: Tuner & Metronome** | 乐器调音器 | 早期被拒，免费红海 |

### 1D. 游戏类 App（8 款 — 独立分组，避免重复）

| 编号 | 状态 | 游戏名称 | 赛道 / 玩法 |
|---|---|---|---|
| `G01` | `[DONE / 已上线]` | **Souq Tycoon** | 阿拉伯市集放置模拟经营 |
| `G02` | `[DONE / 已上线]` | **Shiba & Lantern Garden** | 柴犬灯笼庭院解谜 |
| `G03` | `[DONE / 已上线]` | **Spin Mower: Blade Clash** | 割草肉鸽动作 |
| `G04` | `[DONE / 已上线]` | **Lantern Bay: Solitaire** | 治愈灯塔纸牌接龙 |
| `G05` | `[IN_REVIEW / 审核中]` | **1/80: Life Simulator** | 人生模拟策略 |
| `G06` | `[IN_REVIEW / 审核中]` | **Cozy Days: Sort & Tidy Up** | 治愈收纳消除 |
| `G07` | `[DRAFT / 草稿]` | **涂鸦鸦躲猫猫** | 涂鸦卡通躲猫猫 |
| `G08` | `[DRAFT / 草稿]` | **MeadowHex: Cozy Village** | 六边形建村拼图 |

---

## 二、待做清单（TODO — 第 4 轮调研结果，双线并行：蓝领高客单 + 端侧离线 AI/媒体）

> 评分标准按 `utility-app-production` Skill：痛点强度 25% + 竞品缺口 25% + 付费意愿 25% + 独立毛利 15% + 过审安全 10%（满分 100 分）。
> 所有新项目统一建在 **`noobclaw/laura_12_18`**，包名前缀建议 `com.lauraco.<app>`（兼顾苹果与即将开通的 Google Play 公司号）。

### 优先级打分与排期表（`#11`–`#18`）

| 编号 | 优先级 | 状态 | 暂定代号 / 英文名 | 赛道方向 | 目标定价 (买断) | 总分 | 痛点/缺口/付费/毛利/过审 | 竞品痛点与差异化切入点 | 建议目标仓库 |
|---|---|---|---|---|---|---|---|---|---|
| `#11` | **P0** | `[TODO]` | **DuctSpec** *(HVAC A2L & Ductulator)* | 蓝领：暖通空调（HVAC） | `$19.99` | **91** | 5 / 4.5 / 5 / 4.5 / 4.5 | **2025–2026 美区 EPA 强制换代 R-454B / R-32（A2L）冷媒**！Reddit `r/HVAC` 吐槽老牌工具转向订阅、地下室/屋顶断网无法验证、广告弹窗极烦。我们做：**全离线 R-454B/R-32/R-410A/R-22 过热度/过冷度 + 等摩阻风管尺（圆/方管互转）+ 静压/Delta-T 调试 PDF 工单**。 | `laura_12_18` |
| `#12` | **P0** | `[TODO]` | **VoicePure** *(Offline AI Noise Remover)* | 端侧 AI/媒体：人声降噪 | `$12.99` | **89** | 4.5 / 4.5 / 4.5 / 4.5 / 5 | **复制 `PixelLift`（账号 #1 销量）爆款公式**！App Store 主力人声降噪/视频去背景音竞品普遍收 `$5.99–$6.99/周` 或 `$44.99/年` 且需上传云端（`AudioAI` 仅 4.3★）。我们做：**100% 端侧离线音视频去风噪/电流声/环境杂音 + 实时 A/B 波形试听 + 批量无损导出**，定价不到竞品 1 个月费用。 | `laura_12_18` |
| `#13` | **P0** | `[TODO]` | **RoofSeam** *(Roof Pitch & Metal Takeoff)* | 蓝领：屋面施工与金属屋顶 | `$19.99` | **86** | 5 / 4.5 / 4.5 / 4 / 4 | `r/Roofing` 痛恨 Roofr/Hover/EagleView `$49–$300/月` 重订阅及按报告收费；App Store 现有屋面计算器大多无评分或周订阅。我们做：**多坡面（Gable/Hip/Valley/Dormer）坡度算量 + 直立锁边金属板（Standing Seam）逐张下料清单 + 瓦片损耗与锁死报价 PDF**（与 `#4 FrameCut` 木工椽子严格区隔）。 | `laura_12_18` |
| `#14` | **P0** | `[TODO]` | **BlurVault** *(Offline Face/Plate/PDF Redact)* | 端侧 AI/隐私：批量打码脱敏 | `$9.99` | **85** | 4.5 / 4 / 4.5 / 4.5 / 5 | 房产经纪、二手车卖家、宝妈、工地完工照刚需！竞品 `Redactly` 买断 `$24.99` / 年付 `$14.99`。我们用 **Apple Vision + Android ML Kit 全端侧离线自动识别人脸、车牌、身份证/电话、多页 PDF 黑框彻底涂黑（非浮层）+ 一键清除 EXIF/GPS**，半价 `$9.99` 一次性买断切入。 | `laura_12_18` |
| `#15` | **P1** | `[TODO]` | **RigVolt** *(Off-Grid 12V–48V Solar & Wire)* | 蓝领/硬核户外：房车/船用离网电工 | `$14.99` | **84** | 4.5 / 4.5 / 4 / 4.5 / 4.5 | `r/vandwellers`、`r/SolarDIY`、`r/GoRVing` 高频痛点，多数人被迫用网页表格（Faroutride/Blue Sea）。做 **12V/24V/48V 往返回路 ABYC 线径（AWG↔mm²）与压降 + LiFePO4 低温降额电池组 + 保险丝匹配 + 完整接线物料 BOM PDF**（与 `#6 VoltRun` 交流电工 NEC 线管严格区隔）。 | `laura_12_18` |
| `#16` | **P1** | `[TODO]` | **WeldBead** *(Welding Filler & Cost Calc)* | 蓝领：焊工与金属加工厂 | `$14.99` | **83** | 4.5 / 4.5 / 4 / 4.5 / 4 | App Store 焊工计算器几乎全无头部评分或收周/年订阅。做 **SMAW/GMAW/FCAW/GTAW 焊条焊丝重量（lb/kg）、熔敷率、热输入（kJ/in）、碳当量预热温度、保护气消耗与焊接工单成本 PDF**（与 `#1 PipeRule` 管工展开严格区隔）。 | `laura_12_18` |
| `#17` | **P1** | `[TODO]` | **HydraSpec** *(Hydraulic Cylinder & Pump Calc)* | 蓝领：重型机械/农机液压维修 | `$19.99` | **82** | 4.5 / 5 / 4 / 4 / 4 | 极度蓝海！重型机械/工程机械/农机维修技师客单价极高，商店几乎无现代双端离线工具。做 **油缸推拉力/回程速度、液压泵马达排量/GPM/扭矩、软管内径流速压降、功率与油箱散热排查单**。 | `laura_12_18` |
| `#18` | **P1** | `[TODO]` | **PlumbFlow** *(IPC/UPC DWV & Pump TDH)* | 蓝领：商业/住宅水暖管道 | `$14.99` | **80** | 4 / 4 / 4 / 4.5 / 4 | 补齐商业/民用给排水规范缺口：**IPC/UPC 给水/排水当量（WSFU/DFU）管径查表、排水管坡度跌落、热水器恢复率、污水泵/增压泵扬程（TDH）与 PDF 验收表**。 | `laura_12_18` |

---

## 三、本轮淘汰 / 避坑红海清单（DO NOT BUILD）

| 淘汰方向 | 淘汰原因（实证） |
|---|---|
| **通用混凝土方量计算器（Concrete Slab Calc）** | App Store 头部 `Concrete Calculator Plus`（Inch Calculator）已有 **27,000+ 评分、4.8★ 且完全免费无广告**，正面硬刚无性价比优势。 |
| **通用 PDF 扫描仪 / 泛文件管理 / 相册清理 / VPN / 万能遥控器** | 重度买量红海 + 高审核风险（4.2 / 4.3）。 |
| **通用单位换算 / 基础计算器 / 简单倒数日** | 极易触发 Apple 4.2（功能过简），且无付费溢价。 |
