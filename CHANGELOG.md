# CHANGELOG

本文档记录《代号：编译奇点 / Codename: Compile Singularity》各里程碑标签的主要变更，以及相对立项文档 [gdd_v1_0.md](gdd_v1_0.md) 的关键数值与机制调整。

---

## Post-`v1.1` 功能冻结收尾（门禁补强）

- **`tools/test_manifest.json`**：登记 `verify_settings_i18n.gd` 为 `gate` 类别（headless 53 项断言），纳入 Windows / Docker / GitHub Actions CI 自动执行。
- **`tests/verify_balance_baseline.gd`**：新增核心数值基线门禁（25 项断言），锁定当前 Boss `max_hp=3200.0`、三类常规敌人 HP/移速/伤害、进化阈值 `15 / 30` 与过载阈值 `35`，防止后续意外改动。
- **`assets/fonts/NotoSansSC-Subset.otf`**：为覆盖新增中文注释字形（`禁 / 这 / 里`），重新子集化至 `345,472 B`（`337.4 KB`，`919` 字形，`check_glyphs.py --include-tests` `0` 缺字）。
- **`CHANGELOG.md` / `README.md`**：补齐版本演进记录与 `gdd_v1_0.md` 数值对照表，并同步测试清单数量。

---

## `v1.1-settings-i18n`（`189f567`）

- **统一设置面板与 6 总线音频布局**（`7091d2f`）：
  - 新增 `autoload/SettingsManager.gd`（持久化至 `user://settings.cfg`，自动迁移旧 `user://music.cfg`）与复用弹窗 `scenes/ui/SettingsOverlay.tscn/.gd`。
  - `default_bus_layout.tres` 新增父总线 `SFX`（6 总线：`Master / SFX / SFX_Weapon / SFX_Explosion / SFX_UI / BGM`），保留原有 Limiter / LowPass / Compressor 效果链与 `LowPass_Music`（slot 0）。
  - 主菜单与暂停页统一收敛至 `设置 / SETTINGS` 入口，支持 `Master / BGM / SFX` 独立静音与 20 格步进音量调节（`Esc` 栈式关闭）。
- **完整中英双语本地化（`中文 / ENGLISH`）**（`7091d2f`）：
  - 新增纯 GDScript 词典 `autoload/Locale.gd`，覆盖全部界面、10 形态、10 补丁、8 生态端口、危险评级与 Boss 阶段提示；支持局内实时切换，无需重启。
  - 无头环境固定默认 `zh` 保证 CI 确定性；桌面与 Web 首次无存档启动自动识别系统语言。
  - 新增 `tests/verify_settings_i18n.gd`（headless `53/53 PASS` + 窗口 `1280×720` / `1920×1080` EN 截图检查）。
  - 子集字体 `NotoSansSC-Subset.otf` 重建为 `344,328 B`（`916` 字形，`0` 缺字）。
- **Web 输入法兼容修复**（`b89a8f1`）：
  - 将 `project.godot` `[input]` 中 11 个按键事件改为 `keycode: 0` + `physical_keycode: <K>`，修复 Web 端中文输入法开启时 `WASD` 无响应问题。
- **GitHub 门面与双语截图**（`1955f01`）：
  - 刷新 `docs/images/`（`v1.1` 中文主菜单、英文设置面板、Wave 5 英文高压连爆图），更新 `README.md` 顶部徽章与 2×2 实机展示。

---

## `v1.0-oscilloscope`（`b1a2685`）

- **80 年代模拟矢量示波器全套界面重构**（`6af188b`、`dd2a501`、`7c19d94`）：
  - 主菜单、战斗 HUD、整备选卡、暂停页、胜利锁相 / 失败坍缩结算页全部统一为低辉光矢量示波器风格（`#070D0C` 底板、0 圆角、`ScopeGlass.gdshader` 玻璃暗角与细粒）。
  - 恢复三色碎片独立几何轮廓（红八边块 / 蓝尖菱形 / 紫六边形），并重绘高反差敌方弹幕与红/蓝/紫/Boss 攻击前摇预警。
  - 彻底统一示波器形态与端口命名；`tests/verify_p2_features.gd` 同步更新预期形态名断言。
- **15 轨同步动态配乐与音频解耦**（`041a6f9`、`7c19d94`、`5f1e307`）：
  - 接入 15 轨 Ogg Vorbis 同步「柔核霓虹」配乐（`MusicDirector.gd` 挂载于 `AudioManager` 子节点）。
  - 静音开关解耦为仅静音 `SFX_*` 总线，与 `BGM` 独立控制；回调无护盾受击音效电平、失真与低通截止（`2500 Hz`）。
- **Boss 与紫怪平衡强化**（`7c19d94`、`5f1e307`、`c5b383a`）：
  - Boss `max_hp` 从 `2200` 上调至 `3200`，弹速提速至 `220/225 px/s`，新增每损 `10%` HP 向 `200~290px` 外剥落 `3` 颗三色碎片（切 P2/P3 另掉 `+5` 大碎片与警示弹幕环）。
  - 同步将 `tests/verify_p0.gd`、`tests/verify_m3.gd`、`tests/verify_visual_and_perf.gd` 中的硬编码 `2200` 改为基于 `boss.max_hp` 的比例表达式。
  - 紫怪（自爆蠕虫）强化为 `22 HP` / `270 px/s` / `95px` 触发与判定半径 / `0.45s` 带惯性减速前滑（`160 → 30 px/s`）与节流嘀声。
- **跨平台容器与导出收口**（`4a13e4e`）：
  - `Dockerfile` 补齐 `default_bus_layout.tres`；`export_presets.cfg` 排除 `assets/audio/README.md`；更新 `docs/test_baseline.md` 第九节与 `docs/images/`。

---

## `v0.9-m3-baseline`（`590e84e`）

- **完整 M1 → M2 → M2.5 → M3 核心玩法与 6 波流程**（`750ea80`）：
  - 全自动最近目标索敌 + 速度预判 / 宽判定瞬发穿透激光、10 形态（0 阶 + 3 一阶 + 6 二阶）、10 枚固件补丁、生态端口选门、三色过载协议与第 6 波三阶段核心杀毒网关 Boss。
- **评测流水线与跨平台工程化**（`b497762`、`ee6c737`、`20cb64d`、`15e126f`、`e180652`）：
  - 新增纯标准库 `tools/run_tests.py`（防假通过判定：`ERROR / EMPTY / CRASH / TIMEOUT / NONDETERMINISTIC / XFAIL / XPASS`）与 `tools/test_manifest.json`。
  - 新增 `Dockerfile`（`debian:bookworm-slim` + Godot `4.2.2.stable` Linux）、`.github/workflows/tests.yml`、`export_presets.cfg`（Windows / Web）与 `tools/serve_web.py`（COOP/COEP 响应头）。
- **关键缺陷根治与中文字体支持**：
  - `78dc8a9`：修复 Mode A `A_g3` 波末待刷预警残留（`TestSpawner.gd` 3 行修改，10/10 端口 `remP=0`）。
  - `472e4f4` → `605120c`：定位并根治 `hammer` 长局跨平台分叉（`Main.gd` 墙钟 `Time.get_ticks_usec()` 改为确定性无缩放步长计时），移除 `linux expected_fail` 特例，双端稳定 `18/18 PASS`。
  - `6b8e08d`：内置子集化 `NotoSansSC-Subset.otf`（OFL 许可）与纯标准库 `tools/check_glyphs.py`，解决 Web 中文方块问题。
  - `0c36aa6`：`tools/run_tests.py --import-first` 升级为两遍冷导入并仅按第二遍日志扫描判定成败，新增 `docs/images/.gdignore`。
- **线上 CI 徽章**（`f5e2267`）：在 `main` 上添加 GitHub Actions 状态徽章（保留 `v0.9-m3-baseline` 标签不动）。

---

## 相对 `gdd_v1_0.md` 的数值与机制改动对照表

| 项目 | `gdd_v1_0.md` 初版设定 | 当前代码实际值 | 改动来源 / 原因 |
| :--- | :--- | :--- | :--- |
| **0 阶空白普攻** | `12` 伤 / `2.5` 发/秒 | `18` 伤 / `3.0` 发/秒 / `900 px/s` / `0.7` 速度预判 | M1 验收：解决前期清怪慢与移动描边打空 |
| **受击无敌帧** | 未写明 | `0.6s` 无敌闪烁 + `80px` 轻微击退 | M1 验收：避免贴脸瞬间连续扣血 |
| **碎片拾取半径** | `48px`（落地 `0.4s` 防误吃） | `75px`（保留 `0.4s` 防误吃） | M1 验收：放宽容错，提升吞噬手感 |
| **同色连锁引爆** | CD `1.2s` / `35` 伤 / `90px` 半径 / `120px` 传导 | CD `0.8s` / `50` 伤 / `115px` 半径 / `160px` 传导 | M1 验收：确保一击炸死普通怪，增强爽感 |
| **进化阈值（一阶 / 二阶）** | `30` / `60` | **`15` / `30`**（`GameState.gd`） | M1 验收：加快前期形态进化节奏 |
| **满阶溢出收益** | 同色球加临时护盾（上限 `30`）+ `2s` `15%` 攻速 | 三色过载协议（阈值 **`35`**，P04 -20%）：红 `+2` 临时护盾（上限 `20`，`4s` 未获后 `2/s` 衰减）、蓝减 CD `0.25s` + `3s` 加速、紫 `1` 枚 `22` 伤追踪飞弹；攒满 `280px` `80` 伤震波清弹 + `6s` 奇点超频 | M2.5 新增并收敛过度膨胀，保留走位压力 |
| **红系近战形态** | 一阶每 10 杀回 1 HP；极红带周期霸体盾 | 劈斩挥砍帧消弹；移除极红 `6s` 自动霸体盾；统一每 15 杀回 1 HP | M2.5 强化对远程反制，同时削减防御冗余 |
| **红·防火墙（Brute）** | HP `45` / 蓄力 `0.6s`（移速 `135` / 伤 `12`） | HP **`35`** / 蓄力 `0.75s`（移速 **`135`** / 伤 **`12`**） | M1 验收：降低开局高压 |
| **蓝·追踪探针（Tracer）** | HP `25` / 间隔 `2.2s` / 弹速 `220 px/s`（移速 `175` / 伤 `10`） | HP **`18`** / 间隔 `2.8s` / 弹速 `175 px/s` / 后撤上限 `110 px/s`（移速 **`175`** / 伤 **`10`**） | M1/M2.5 验收：确保近战形态能追上远程怪 |
| **紫·自爆蠕虫（Worm）** | HP `18` / 移速 `215` / `50px` 原地停 `0.4s`（伤 `15`） | HP **`22`** / 移速 **`270`** / `95px` 触发与判定半径 / `0.45s` 惯性前滑 `160 → 30 px/s`（伤 **`15`**） | `v1.0`（`c5b383a`）：提升紫怪压迫感与存在感 |
| **核心杀毒网关（Boss）** | HP `2200` / 弹速 `175 px/s` / 仅靠护卫供球 | HP **`3200`** / P1·P3 弹速 `220/225 px/s` / 每损 `10%` HP 向 `200~290px` 剥落 `3` 颗碎片（切 P2/P3 另掉 `+5` 大碎片与警示环） | `v1.0`（`7c19d94`、`5f1e307`）：补足 Boss 战碎片补给并提高压迫感 |
| **视觉与音频架构** | 极简高对比霓虹风 / sfxr 音效 | 80 年代低辉光模拟矢量示波器 UI + 6 总线模拟滤波 + 15 轨动态 OGG 配乐 + `SettingsOverlay` + 中英双语 | `v1.0` & `v1.1` 视听与国际化升级 |
