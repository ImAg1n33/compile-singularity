# 测试设计说明（Test Design Notes）

本文档按 `tests/` 目录下全部 **17 个自动化测试脚本**整理各自的设计意图，包括：**验证什么 / 防什么（不这么设计可能出现的问题）/ 关键代码位置**。

---

## 1. `tests/verify_bugfix_m25.gd`（gate · 25 项断言）
- **验证什么**：开局出生点原地挂机不受误伤（原点生成安全），以及 M2.5 收敛后的过载阈值（35）、护盾衰减、极红移除周期霸体盾与击杀回血调整。
- **防什么**：防止动态节点在 `add_child()` 之后才设置 `global_position`，导致首帧碰撞箱位于 `(0, 0)` 伤害玩家；若只测“玩家主动走位打怪”，很难稳定捕获开局原地受击。
- **关键代码位置**：`tests/verify_bugfix_m25.gd:7`（`_assert`）、`:170`（`quit(0 if _failures.is_empty() else 1)`）。

## 2. `tests/verify_m3.gd`（gate · 54 项断言）
- **验证什么**：M3 核心链路——`AudioManager` 波形生成与信号、Boss 生成与 P1/P2/P3 阶段切换、Boss 死亡慢动作恢复 `Engine.time_scale = 1.0`、`VictoryOverlay` 统计展示与 `reset_run()` 清理。
- **防什么**：防止慢动作计时器遗漏 `process_always = true`，或在胜利/重开时未归位 `Engine.time_scale`（单看“Boss 血量归零”会误判通过）。
- **关键代码位置**：`tests/verify_m3.gd:7`、`:107`、`:168-199`。

## 3. `tests/verify_m321_chain_accounting.gd`（gate · 8 项断言）
- **验证什么**：同色连锁引爆记账边界——全空、全中、未中后中、中后未中、重叠双链、多跳多杀只计 1 次、清场/重开清理。
- **防什么**：防止使用全局布尔值 `chain_hit = true` 代替独立链 ID，避免在双链重叠或连炸多怪时重复记账或串链。
- **关键代码位置**：`tests/verify_m321_chain_accounting.gd:19`、`:208-211`；`autoload/GameState.gd:71-72`（`active_explosion_chain_id`）。

## 4. `tests/verify_m32_p1_hud.gd`（gate · 43 项断言）
- **验证什么**：`BossPanel` 在 Boss 进场、上方巡逻、P2 激光、冲锋、角落及底边等位置下，不与 HUD 控件或 Boss 核心/预警框重叠；底部/顶部动态避让带迟滞；间歇期 P04 触发进化时不弹出 `CompileBanner` 或挡在 `IntermissionUI` 后的提示。
- **防什么**：防止只在静态初始帧检查 HUD，漏掉 Boss 移至底部或震屏时的重叠与闪烁；注意 headless 模式下仅覆盖 `1280×720`，`1920×1080` 需在窗口模式运行才会加入检查。
- **关键代码位置**：`tests/verify_m32_p1_hud.gd:37-55`（`_check_hud_no_overlap`）、`:60-64`（`res_list` 分辨率判断）、`:91`。

## 5. `tests/verify_m32_p1_pause.gd`（gate · 83 项断言）
- **验证什么**：未暂停对照序列 `[1,2,3,4]`、在跳 1/2/3 后暂停与连续多次暂停、吸收 Tween 在 Esc 下冻结与恢复，以及 **5 种连锁中断时机**（间歇期、暂停中 F1、死亡、Boss 胜利、暂停回主菜单）+ Boss 死亡慢动作期间按 F1 不泄漏胜利状态。
- **防什么**：防止“连锁尚未启动（`_pop_count == 0`）或已经炸完（`_pop_count == 4`）就触发切换”的空中断假通过；脚本在每次切换前强制断言 `_pop_count > 0 and _pop_count < 4`。
- **关键代码位置**：`tests/verify_m32_p1_pause.gd:246-247`（窗口/无头标记）、`:274-276`、`:287-289`、`:300-302`、`:316-318`、`:340-342`、`:347-349`、`:376-386`。

## 6. `tests/verify_m32_p2_focus_p08.gd`（gate · 82 项断言）
- **验证什么**：6 种界面（patch/port/boss_confirm/gameover/victory/pause）同帧按 F1 的焦点与状态安全、P08 精准磁力过滤拾取边界（`104px` 可吸 / `106px` 不可吸）、P01/P02/P04/P06/P10 联合数值与动态文案一致性，以及 **10 轮 F1 重开**的对象/节点/孤立节点增长监控。
- **防什么**：防止单次重开难以暴露的缓慢信号重复连接或孤儿节点泄漏，以及 UI 文案写死导致与实际冷却/阈值数值脱节。
- **关键代码位置**：`tests/verify_m32_p2_focus_p08.gd:103`、`:306-308`（104/106px 边界）、`:326-327`（P10 动态文案校验）、`:336-350`（10 轮 `Performance.get_monitor`）。

## 7. `tests/verify_p0.gd`（gate · 30 项断言）
- **验证什么**：P0 核心战斗与结算边界——如爆裂重锤致命一击对 Boss 只发出 1 次 `game_victory`、紫系病毒标记能正确结算 Boss 致命击杀等。
- **防什么**：防止多段击打或延迟 DoT 在死亡同帧重复触发胜利信号、或跳过死亡结算路径。
- **关键代码位置**：`tests/verify_p0.gd:145-156`、`:404-418`。

## 8. `tests/verify_p1.gd`（gate · 58 项断言）
- **验证什么**：P1 固件补丁（P01–P10）、三色过载协议、奇点超频与阶段流转逻辑。
- **防什么**：防止补丁效果硬编码在单个武器内或忽略叠层/重置逻辑导致的跨补丁回归。
- **关键代码位置**：`tests/verify_p1.gd:8`、`:252-254`。

## 9. `tests/verify_p2_features.gd`（gate · 44 项断言）
- **验证什么**：P2 特性——间歇期摘要（受伤 HP、差 2 颗进化的蓝球提示、一阶进二阶的三条精确进化结果预告）、补丁预览与相关战斗机制。
- **防什么**：防止静态写死 UI 摘要文字或漏算 `P04` 减免后的阈值，避免向玩家展示错误指引。
- **关键代码位置**：`tests/verify_p2_features.gd:71-89`、`:434-436`。

## 10. `tests/verify_six_forms_boss.gd`（gate · 38 项断言 · `[SPECIALIST_FIXTURE]`）
- **验证什么**：6 种二阶形态各打 5 局真实武器 Boss 战（`--runs=5 --seed=17`），统计伤害来源与胜率，并附带 `MainMenu → Start → Pause → Defeat → Retry → Menu` UI 生命周期冒烟。
- **防什么**：防止把“直接配置二阶形态打 Boss”混充为“完整自然通关”。该脚本显式标注 `[SPECIALIST_FIXTURE]` 并禁止 `boss.take_damage` 作弊调用；当前基线中 `purple_t2` 胜率为 `2/5`，其余 5 形态均 `5/5`。
- **关键代码位置**：`tests/verify_six_forms_boss.gd:3-5`、`:239`、`:294`、`:338`。

## 11. `tests/verify_m32_natural_full_run.gd`（gate · 4 routes · 结构化输出无字面量 `[PASS]`）
- **验证什么**：从 `MainMenu.tscn` 真实点击开始，不注入能量、不跳波、不中途 `reset_run()`，实打实打通 Wave 1–5 → 补丁/端口选择 → Wave 6 Boss 三阶段 → 胜利回主菜单再开第二局（`hammer` / `purple` / `blue`）及自然死亡闭环（`defeat_loop`）。
- **防什么**：防止专项夹具掩盖“某条进化路线前期凑不齐碎片”、“端口选门卡死”、“第二局开局状态未重置”等串联缺陷。此前跨平台逐帧追踪定位到 `hammer seed=31` 在 **`f=3001`** 因 `scenes/main/Main.gd` 的墙钟顿帧计时器（`Time.get_ticks_usec()`）产生竞态分叉；改为确定性无缩放步长计时后已消除特例，双端均稳定 `18/18 PASS`（详见 `docs/test_baseline.md` 第八节）。
- **关键代码位置**：`tests/verify_m32_natural_full_run.gd:4-5`、`:202-262`。

## 12. `tests/verify_m32_wave45_abc.gd`（gate · Mode A/C · 结构化输出无字面量 `[PASS]`）
- **验证什么**：W4/W5 真实场景 A/C 节奏对照（主测种子 `17,31,59`）、双分支因果检查（Group 2）及 5 种端口审计 + 留出种子 `73,101,137`（Group 3），验证无跨色污染、生成距离 `>= 279.5`、上限与精英数达标。
- **防什么**：脚本第 5 行明文禁止早期同步引爆捷径；同时区分主测与留出种子，防止围绕固定测试种子过拟合。早期基线曾检出 Mode A `--group=3` 在波末因浮点余数与缺停刷留白导致 `GROUP3_AUDIT_FAILURES=7`，现已通过 `scenes/main/TestSpawner.gd` 方案 ①-b 修复，Windows 与 Docker Linux 均稳定 `PASS`（`remP=0, remE=0, cancelled_wave_end=0`）。
- **关键代码位置**：`tests/verify_m32_wave45_abc.gd:5`、`:9-10`、`:580-683`、`:710`。

## 13. `tests/verify_m321_w5_causal.gd`（gate · 结构化输出无字面量 `[PASS]`）
- **验证什么**：W5 在严格同局面、同输入、同随机状态下对比“主动引爆”与“留片不炸”的逐帧因果解围效果，支持 `--hitstop=isolated`（隔离墙钟顿帧）与 `--hitstop=normal`。
- **防什么**：防止未锁死移动输入与随机状态而把刷怪位置差异误判为引爆收益；同时严格筛选有效起爆机会，避免空炸或无敌群的无效样本。
- **关键代码位置**：`tests/verify_m321_w5_causal.gd:5-10`、`:426`、`:510-513`。

## 14. `tests/verify_m321_w4_detour.gd`（experiment · 总是返回 `0`）
- **验证什么**：从同一 pre-40s 状态分叉，对比 W4 休整窗口（40–44s）内“持续绕场 `fixed_orbit`”与“主动折返拾取 `active_detour`”的收益与风险，分类记录 `NO_REACHABLE_FRAG`/`OFF_ROUTE_TOO_FAR`/`UNSAFE_DETOUR`/`PICKUP_SUCCESS`。
- **防什么**：防止只统计“整波总拾取数”而掩盖休整窗口是否真的允许安全折返回收碎片。
- **关键代码位置**：`tests/verify_m321_w4_detour.gd:3-11`、`:288-298`。

## 15. `tests/verify_m32_six_forms_w45_economy.gd`（experiment · 总是返回 `0`）
- **验证什么**：六种二阶形态 + 一阶进入 W4 在 Mode A/C 与 3 种子下的完整资源经济表（88 行 CSV：按色掉落、拾取、过期、引爆消耗、超频次数、P03 回血与结算护盾）。
- **防什么**：防止仅测单一强势形态（如极蓝）而掩盖近战或紫系流派在资源溢出与过期上的差异。
- **关键代码位置**：`tests/verify_m32_six_forms_w45_economy.gd:3-7`、`:241-250`。

## 16. `tests/verify_p2_wave45_ab.gd`（experiment · 总是返回 `0`）
- **验证什么**：早期 P2-11 对连续节奏（baseline）与脉冲节奏（burst）在 3 策略 × 3 种子（18 局）下的 W4/W5 对比数据。
- **防什么**：该脚本保留了早期 `_trigger_sync_detonate_chain` 同步捷径作为历史实验记录；后续正式门禁已迁移至 `verify_m32_wave45_abc.gd` 的真实异步链路。
- **关键代码位置**：`tests/verify_p2_wave45_ab.gd:3-11`、`:87`、`:155`、`:345`。

## 17. `tests/verify_visual_and_perf.gd`（windowed · headless 返回 `2`）
- **验证什么**：在真实窗口渲染下切换 `1280×720` 与 `1920×1080` 采集 `23` 张 PNG（主菜单、补丁选卡、Boss 各阶段/角落/避让、暂停、胜利、高压场景），并执行 **70 敌 + 100 碎片** A-B-B-A（关闭/开启/开启/关闭连锁预览）`n=180` 帧性能基准。
- **防什么**：防止在 headless 下产出空帧或 `0ms` 假耗时（脚本检测到 `DisplayServer.get_name() == "headless"` 时显式 `quit(2)` 拒绝）；A-B-B-A 顺序可抵消冷热缓存与升温漂移。
- **关键代码位置**：`tests/verify_visual_and_perf.gd:121-125`、`:131`、`:193`、`:293`、`:301`。
