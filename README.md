# 代号：编译奇点 / Codename: Compile Singularity

[![Tests](https://github.com/ImAg1n33/compile-singularity/actions/workflows/tests.yml/badge.svg)](https://github.com/ImAg1n33/compile-singularity/actions/workflows/tests.yml)
![Godot 4.2.2](https://img.shields.io/badge/Godot-4.2.2.stable-478CBF?logo=godotengine&logoColor=white)
![Release](https://img.shields.io/badge/release-v1.1--settings--i18n-00E5FF)
![Languages](https://img.shields.io/badge/languages-%E4%B8%AD%E6%96%87%20%7C%20EN-F0F6FF)

> 一款基于 **Godot 4.2.2（GDScript）** 开发的 80 年代模拟矢量示波器 2D 俯视角肉鸽游戏，并配套了一套面向 **Coding Agent / 游戏引擎评测** 的可复现自动化验证流水线（Python 标准库批量运行器 + 防假通过判定 + Docker Linux 跨平台对比 + 窗口截图与 A-B-B-A 性能基准）。
>
> *A 2D top-down roguelite inside an 1980s analog vector oscilloscope — absorb shards to evolve and fuse in real time, or detonate matching-color chains — paired with a reproducible Godot + Docker CI verification harness.*

- **当前版本**：`v1.1-settings-i18n`（含功能冻结门禁收尾；变更记录与 `gdd_v1_0.md` 数值对照详见 [CHANGELOG.md](CHANGELOG.md)）
- **引擎版本**：Godot `4.2.2.stable.official.15073afe3`（桌面默认 Forward Plus；Web 导出使用 GL Compatibility，**推荐优先下载 Windows 版体验完整 HDR 辉光，Web 版定位为快速预览**）
- **开发方式**：**Coding Agent 负责编码，本人负责需求拆解、验收条件设计与结果审核**

---

## 实机截图（`v1.1` 双语 · `1280×720`）

| `v1.1` 主菜单与三通道极坐标图（中文） | `v1.1` 统一设置面板与实时中英切换（English） |
| :---: | :---: |
| ![主菜单](docs/images/mainmenu.png) | ![英文设置面板](docs/images/settings_en.png) |
| **Wave 5 高压混战与 100 碎片连爆预览（English）** | **Wave 6 核心杀毒网关 Boss P2 交叉激光与过载护盾（中文）** |
| ![高压混战](docs/images/combat_pressure.png) | ![Boss P2](docs/images/boss_p2.png) |

---

## 一、快速上手与操作说明

### 本地运行 / 预览
- **Godot 编辑器**：使用 Godot `4.2.2.stable` 打开工程目录，按 **`F5`** 直接运行（主场景为 `res://scenes/ui/MainMenu.tscn`）。
- **Web 导出本地测试（带 COOP/COEP 头）**：导出 Web 包到 `build/web/` 后，运行 `python tools/serve_web.py` 在本地浏览器测试 SharedArrayBuffer 与 WebAudio。

### 操作说明 / Controls

| 按键 | 功能 |
| :--- | :--- |
| `WASD` / 方向键 | 全向零惯性移动（武器全程自动索敌，无需手动瞄准；`InputMap` 绑定 `physical_keycode`，兼容 Web 中文输入法） |
| `空格` / `鼠标右键` | 对 `320px` 内最近碎片触发同色连锁引爆 |
| `Esc` | 暂停 / 打开 **设置（Master / BGM / SFX 三路音量与静音 + 实时中文 / ENGLISH 切换）** |
| `F1` | 快速重开本局 |

---

## 二、玩法概述（以代码实际实现为准）

玩家操控纯 2D 零惯性移动的赛博病毒核心（基础 `HP=100`，移速 `260 px/s`，受击无敌帧 `0.6s`，**全自动最近目标索敌射击**），击杀红/蓝/紫三色敌人掉落对应颜色的**数据碎片**：

- **靠近吞噬（成长）**：拾取半径 `75px`（掉落后 `0.4s` 防误吃，存活 `18s`），填满能量条触发实时形态进化。
- **右键 / 空格引爆（清屏）**：锁定 `320px` 内最近碎片触发**同色多米诺连锁引爆**（冷却 `0.8s`，单颗伤害 `50`，爆炸半径 `115px`，同色传导半径 `160px`，异色碎片免疫爆炸并被冲击波推开）。

### 已实现核心内容
- **3 种常规敌人 + 精英修饰**：
  - `红·防火墙`（Brute）：HP `35`、移速 `135`、接触伤 `12`（蓄力预警冲锋）
  - `蓝·追踪探针`（Tracer）：HP `18`、移速 `175`、弹幕伤 `10`
  - `紫·自爆蠕虫`（Worm）：HP `22`、移速 `270`、自爆伤 `15`（`95px` 触发与判定半径、`0.45s` 带惯性减速前滑 + 扩散警戒圈与节流嘀声）
  - 精英怪体形缩放、掉大型碎片（能量 `+5`）
- **10 个形态（0 阶 + 3 一阶 + 6 二阶）**：
  - 0 阶：`空白核心`
  - 一阶（阈值 `15`）：`赤红·截断协议`（劈斩消弹）、`幽蓝·穿透协议`（宽判定瞬发穿透激光）、`剧紫·注入协议`（病毒标记引爆）
  - 二阶（阈值 `30`）：`极红·过载环路`、`极蓝·相干射线`、`极紫·递归虫群`、`红蓝·回环锯波`、`红紫·雪崩击穿`、`蓝紫·谐波分频`
- **满阶三色过载协议 & 过载奇点**：二阶后吞噬任意颜色碎片推进过载奇点条（阈值 `35`，受 P04 补丁减免），红→`+2` 临时护盾（上限 `20`，4s 未获得后每秒衰减 `2`），蓝→减引爆 CD `0.25s` + 移速/攻速加成，紫→`1` 枚追踪病毒飞弹（`22` 伤）；攒满触发 `280px` 震波清弹与 `6s` 奇点超频。
- **6 波单局结构 + 10 枚固件补丁 + 生态选门**：
  - Wave 1–5（时长 `35/45/50/55/60s`，同屏上限 `25/35/45/55/70`）→ 波次间先选补丁（`P01`～`P10`）再选下一波生态端口（三色配比与词条）
  - Wave 6：**核心杀毒网关 Boss**（HP `3200`，P1/P2/P3 三阶段：`220/225 px/s` 高反差警示弹幕、双轨交叉红色扫描激光、冲锋、收缩防火墙；每损失 `10%` HP 向 `200~290px` 外剥落 `3` 颗三色碎片，切入 P2/P3 额外掉落 `1` 颗大碎片 `+5` 并释放警示弹幕环，同时定期召唤三色护卫小队）
- **视听、设置与双语本地化（`v1.1`）**：
  - 80 年代低辉光模拟矢量示波器全套界面（主菜单、战斗 HUD、整备选卡、暂停页、统一 `SettingsOverlay`、胜利锁相 / 失败坍缩结算页 + `ScopeGlass.gdshader` 玻璃暗角与细粒）；三色碎片保留独立几何轮廓（八边块/尖菱形/六边形）。
  - 6 总线模拟滤波混音（`Master / SFX / SFX_Weapon / SFX_Explosion / SFX_UI / BGM`），统一设置面板提供三路 20 格步进音量条与独立静音开关，持久化至 `user://settings.cfg`；自带程序化音效（支持[按文件名替换 OGG / WAV](assets/audio/README.md)）与 15 轨 Ogg Vorbis 同步[「柔核霓虹」动态配乐](tools/music/README.md)。
  - 内置纯 GDScript 词典 `Locale.gd`，覆盖全部界面、10 形态、10 补丁、8 生态端口与 Boss 提示，支持局内即时切换 **中文 / ENGLISH**（无头环境固定默认 `zh` 保证 CI 确定性）。

---

## 三、工程结构简介

```text
res://
├── autoload/        # 5 个 Autoload：SignalBus.gd、SettingsManager.gd、Locale.gd、GameState.gd、AudioManager.gd（子节点挂载 MusicDirector.gd 与 InstrumentSounds.gd）
├── default_bus_layout.tres  # Master / SFX / SFX_Weapon / SFX_Explosion / SFX_UI / BGM 六总线布局
├── resources/       # EnemyData / EvolutionFormData / PatchData / PortNodeData 及对应 .tres 配置
├── scenes/
│   ├── main/        # Main.tscn、ArenaBackground.gd、ScopeFace.gd、GroundEchoes.gd、ScreenShakeCamera.gd、TestSpawner.gd
│   ├── player/      # Player.tscn、BeamTrace.gd 及 weapons/（全形态武器子场景与弹道）
│   ├── enemies/     # BaseEnemy.tscn、Boss.tscn、BossLaserHazard.tscn、EnemyBullet.tscn
│   ├── objects/     # DataFragment.tscn、ExplosionVFX.tscn、FriendlyWormMinion.tscn、OverloadVirusMissile.tscn
│   └── ui/          # MainMenu.tscn、SettingsOverlay.tscn/.gd、BattleHUD.tscn、IntermissionUI.tscn、PauseMenu.tscn、MusicControl.gd、Scope.gd、ScopeGlass.gdshader、ScopeTrail.gd
├── assets/          # fonts/（NotoSansSC-Subset.otf + OFL）、audio/music/（15 轨 OGG）、shaders/（hit_flash.gdshader）
├── tests/           # 19 个 Godot 自动化测试 / 实验 / 窗口截图基准脚本
├── tools/           # run_tests.py、test_manifest.json、check_glyphs.py、serve_web.py 及 music/（离线配乐合成工程）
├── docs/            # test_baseline.md、test_design_notes.md、images/
├── CHANGELOG.md     # v0.9 / v1.0 / v1.1 变更日志与相对 gdd_v1_0.md 的数值对照
├── Dockerfile       # debian:bookworm-slim + Godot 4.2.2 Linux headless 评测镜像
├── export_presets.cfg
└── .github/workflows/tests.yml
```

---

## 四、自动化验证设计（核心工程亮点）

### 4.1 一键运行方式

```powershell
# 本机运行（Windows，需替换为本机 Godot 4.2.2 控制台版与 Python 3 路径）
python tools/run_tests.py `
  --godot D:\godot\Godot_v4.2.2-stable_win64_console.exe `
  --import-first --category gate --jobs 4 --out test_outputs/win_gate

# 单独运行 v1.1 设置面板与中英双语验证脚本（无头 53 项断言）
D:\godot\Godot_v4.2.2-stable_win64_console.exe --headless --fixed-fps 60 `
  --path . --script res://tests/verify_settings_i18n.gd

# 确定性重复检测（同一种子跑 2 遍，输出或退出码不一致判为 NONDETERMINISTIC）
python tools/run_tests.py --godot <GODOT_BIN> --filter verify_m321_chain_accounting --repeat 2

# 严格标签审计（强制检查字面量 [PASS]）
python tools/run_tests.py --godot <GODOT_BIN> --filter verify_m32_natural_full_run_defeat_loop --strict-pass-tag

# Docker Linux 容器运行（与本机版本完全一致的 Godot 4.2.2.stable）
docker build -t compile-singularity-test .
docker run --rm -v "${PWD}/test_outputs/docker:/out" compile-singularity-test `
  python3 tools/run_tests.py --import-first --category gate --jobs 4 --out /out

# 窗口截图与 A-B-B-A 性能基准（需图形环境，不可加 --headless）
python tools/run_tests.py --godot <GODOT_BIN> --category windowed --allow-windowed
```

### 4.2 全 19 个测试脚本一览

> `tools/test_manifest.json` 共登记 **24 项**运行（其中 **`gate` 20 项**、实验 3 项、窗口基准 1 项），CI 每次推送自动执行全部 **20 项门禁**（含 `verify_settings_i18n.gd` 与 `verify_balance_baseline.gd`）。

| 脚本 | 类别 | 覆盖内容 | 防止的“假通过”或回归 |
| :--- | :---: | :--- | :--- |
| `verify_bugfix_m25.gd` | gate | 原点误伤修复与 M2.5 数值收敛（25 项断言） | 防止动态节点先 `add_child` 后定位导致开局原地掉血 |
| `verify_m3.gd` | gate | 音频、Boss 三阶段、胜利结算与状态重置（54 项断言） | 防止 Boss 慢动作未恢复 `time_scale=1.0` 或结算数据残留 |
| `verify_m321_chain_accounting.gd` | gate | 连锁记伤边界（全空/全中/重叠双链/多跳多杀，8 项断言） | 防止有效引爆重复记账或漏记 |
| `verify_m32_p1_hud.gd` | gate | BossPanel 避让、迟滞与间歇期横幅抑制（43 项断言） | 防止血条/提示遮挡 Boss 核心或间歇期弹出战斗横幅 |
| `verify_m32_p1_pause.gd` | gate | 暂停恢复与 5 种连锁中断时机（83 项断言） | 强制在切换前断言 `0 < _pop_count < 4`，防止空链“假中断” |
| `verify_m32_p2_focus_p08.gd` | gate | 同帧 F1 焦点安全、P08 边界与 10 轮重开内存回归（82 项断言） | 防止节点/对象跨局泄漏及 UI 焦点卡死 |
| `verify_p0.gd` | gate | P0 核心战斗与 Boss 致命结算（30 项断言） | 防止致命一击双触发胜利/死亡信号 |
| `verify_p1.gd` | gate | P1 补丁、过载与阶段流程（58 项断言） | 防止补丁数值与过载阈值回归 |
| `verify_p2_features.gd` | gate | P2 间歇摘要、连锁预览与重锤残骸（44 项断言） | 防止动态文案与实际生效参数脱节 |
| `verify_six_forms_boss.gd` | gate | 六种二阶形态真实武器 Boss 专项 + UI 冒烟（38 项断言） | 显式标注 `[SPECIALIST_FIXTURE]`，禁止混作自然通关证明 |
| `verify_m32_natural_full_run.gd` | gate | 从主菜单真实输入起玩的 4 条路线（hammer/purple/blue/defeat_loop） | 禁止注入能量、跳波或中途 `reset_run()`，验证完整闭环 |
| `verify_m32_wave45_abc.gd` | gate | W4/W5 Mode A/C 分组对照、端口审计与留出种子（73/101/137） | 禁用同步引爆捷径，捕获 Mode A 尾声 `remP` 残留与审计失败 |
| `verify_m321_w5_causal.gd` | gate | W5 锁定输入逐帧因果对照（`--hitstop=isolated`） | 同局面/同输入/同种子双分支对照，防止靠换种子掩盖解围收益 |
| `verify_settings_i18n.gd` | gate | 统一设置面板、6 总线音量/静音、`user://settings.cfg` 持久化与 ZH/EN 双语切换（headless 53 项断言 + 窗口截图） | 防止音量/静音串总线、存档失效或英文 UI 截断重叠 |
| `verify_balance_baseline.gd` | gate | 核心数值基线锁（Boss `3200 HP`、三类敌人 HP/移速/伤害、进化与过载阈值 `15/30/35`，25 项断言） | 防止意外改坏已验收的关键数值 |
| `verify_m321_w4_detour.gd` | experiment | W4 休整窗口（40–44s）绕场 vs 折返拾取实验 | 只输出 CSV 量化回收成本与风险，不作为门禁硬判 |
| `verify_m32_six_forms_w45_economy.gd` | experiment | 六形态 + 一阶进 W4 的 A/C 资源经济表 | 采集掉落/拾取/过期/消耗/超频数据，定位节奏失衡 |
| `verify_p2_wave45_ab.gd` | experiment | 早期 P2-11 W4/W5 连续 vs 脉冲 18 局实验 | 历史对照实验（含旧同步引爆函数，已被 `wave45_abc` 替代） |
| `verify_visual_and_perf.gd` | windowed | 1280×720 / 1920×1080 截图与 70 敌 + 100 碎片 A-B-B-A 基准 | headless 下显式 `quit(2)` 拒绝，防止假截图/假帧率 |

### 4.3 “防糊弄测试”设计（精确代码位置）

1. **自然通关与专项夹具严格隔离**：
   - `tests/verify_six_forms_boss.gd:3-5` 显式标记 `[SPECIALIST_FIXTURE]`，声明其直接配置二阶形态打 Boss、**不可作为自然通关证明**。
   - `tests/verify_m32_natural_full_run.gd:4-5` 禁止注入能量、禁止跳波、禁止中途 `reset_run()`，必须从 `MainMenu.tscn` 真实输入一路打到 Boss 胜利/失败与再开局。
2. **禁止同步捷径，必须走真实输入与异步链路**：
   - 早期实验脚本 `tests/verify_p2_wave45_ab.gd:87,155` 曾使用 `_trigger_sync_detonate_chain` 同步捷径；后续门禁脚本 `tests/verify_m32_wave45_abc.gd:5` 明文禁止同步捷径，改为真实 `Input` 动作与异步多米诺连锁。
   - `tests/verify_m32_p1_pause.gd:276,289,302,318,349` 在 5 种中断场景（间歇期、暂停中 F1、死亡、Boss 胜利、暂停回主菜单）切换前**强制断言 `_pop_count > 0 and _pop_count < 4`**，杜绝“链根本没起爆就宣称中断成功”。
3. **固定步长 + 主测/留出双种子组保证可复现**：
   - 所有测试均以 `--fixed-fps 60` 运行；`tests/verify_m32_wave45_abc.gd:9-10` 区分 `MAIN_SEEDS = [17, 31, 59]` 与留出复核 `HOLDOUT_SEEDS = [73, 101, 137]`。
   - `tests/verify_m321_w5_causal.gd:9,426` 通过 `--hitstop=isolated` 显式标注并隔离墙钟顿帧，确保双分支逐帧因果可比。
4. **运行器防“假通过”判定与导入退出码策略**：
   - `tools/run_tests.py:113-134`（`_classify_single_run`）严格按优先级判定：`TIMEOUT` → `CRASH`（退出码非 0/1/2）→ `ERROR`（即便退出码为 `0`，只要含 `SCRIPT ERROR`/`ERROR:`/`Parse Error`/`Failed to load`，见 `:34-39`）→ `FAIL` → `EMPTY`（门禁零通过标记）→ `DATA`/`PASS`。
   - `tools/run_tests.py` 实现 `--repeat N` 归一化哈希比对，不一致则标 `NONDETERMINISTIC`；并支持按平台生效的 `expected_fail`（必须填写 `reason` 与 `baseline_ref`）：命中预期失败标为 `XFAIL`，意外通过则标为 `XPASS` 并以非零退出码提醒。
   - `tools/run_tests.py`（`run_import_check`）采用**两遍 `--headless --import --quit` + 日志扫描**判定：Godot 4.2.2 在无 `.godot/` 的冷启动首遍会先解析 `autoload/GameState.gd`，再注册全局 `class_name` 缓存，产生瞬时 Parse Error（且 Linux 下退出码仍为 `0`；Windows 下则可能无错返回 `1`）。因此首遍用于生成 `.godot/global_script_class_cache.cfg`，**仅按第二遍日志**判定成败，并白名单 2 条已知无害 headless 编辑器警告；同时自动在测试输出目录写入 `.gdignore` 防止资产误导入。
   - `tools/check_glyphs.py`（纯标准库 SFNT `cmap` 解析）校验内置子集字体 `assets/fonts/NotoSansSC-Subset.otf` 对全项目 `.gd`/`.tscn`/`.tres` 字符 100% 覆盖。

---

## 五、开发方式说明

本项目采用 **“人机协作评测驱动开发”**：**Coding Agent 负责编码，本人负责需求拆解、验收条件设计与结果审核**（包括里程碑拆分、P0/P1/P2 分级判据、反假通过测试设计、实机试玩复核与跨平台基线审查）。

---

## 六、已知问题与验证状态（均如实记录，未掩盖）

1. **Web 版辉光（Glow/Bloom）偏弱**：受 Godot 4.2 Compatibility 渲染器限制，Web 版泛光光晕弱于 Windows Forward Plus 版；改用低辉光矢量示波器美术后，Web 端观感更利落但仍推荐优先下载 Windows 版获取完整体验。内置子集字体 `NotoSansSC-Subset.otf`（OFL 许可，**`345,472 B` / `337.4 KB`，`919` 字形**）已通过 `check_glyphs.py --include-tests` 验证：**`748` 唯一字符（`637` CJK 汉字），`Missing chars: 0`**。
2. **已根治的跨平台与门禁缺陷（留档备查）**：
   - Mode A `A_g3` 波末预警残留：已通过 `scenes/main/TestSpawner.gd` 3 行修复（方案 ①-b），双端 10/10 端口均 `remP=0, remE=0, cancelled_wave_end=0`。
   - `hammer` 长局跨平台分叉（`f=3001`）：原因为 `scenes/main/Main.gd` 曾用墙钟 `Time.get_ticks_usec()` 恢复 `0.25×` 慢动作；改为确定性无缩放步长计时后已移除 `hammer` 的 `linux expected_fail` 特例（`run_tests.py` 通用 `XFAIL`/`XPASS` 机制仍完整保留），Windows 与 Docker Linux 均稳定 **`18/18 PASS`（退出码 `0`）**（详见 [test_baseline.md](docs/test_baseline.md) 第八、九节）。
3. **3 个门禁脚本未输出字面量 `[PASS]`**：`verify_m32_natural_full_run`、`verify_m32_wave45_abc`、`verify_m321_w5_causal` 使用结构化完成行（`--strict-pass-tag` 会将其判定为 `EMPTY`）。
4. **Boss 加强后专项夹具胜率分布变化**：在 `3200 HP` Boss + 紫怪强化基线下，3 条自然通关路线（含补丁、走位与吃碎片）全部满血稳定通关；但在零补丁、纯绕圈不躲弹、不吃碎片的 `verify_six_forms_boss.gd` 专项夹具中（机制断言 `38/38 PASS`），胜率合计为 `20/30`（`red_t2`/`blue_t2`/`red_blue_t2` 为 `5/5`，`red_purple_t2` 为 `4/5`，`purple_t2` 为 `1/5`，`blue_purple_t2` 为 `0/5`）。
5. **跨平台验证状态 & CI**：
   - **Windows 本机**：`18/18 PASS`（`run_tests.py --category gate`）、`verify_settings_i18n.gd` `53/53 PASS`（含 1280×720 / 1920×1080 英文窗口截图校验）、`verify_m32_p1_hud.gd` `80/80 PASS`。
   - **Docker Linux 冷启动**：两遍导入 `77 → 0`，`18/18 PASS`，`verify_settings_i18n.gd` `53/53 PASS`。
   - **GitHub Actions 云端 Linux CI**：已实测全绿通过（两遍冷导入 + 18/18 门禁测试通过）；多数 headless 脚本退出时带 1 条 Dummy 音频驱动 `ObjectDB instances leaked at exit` warning。
