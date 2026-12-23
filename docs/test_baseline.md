# 测试基线报告（Step 1 Baseline）

本报告记录了在不修改任何游戏代码与 `tests/` 脚本的前提下，于 Windows 本机对 `D:\rougelike\tests\` 下全部 **17 个 GDScript 测试脚本**（共 23 次主批次调用 + 2 次延长超时补跑）的真实执行基线。

- 测试日期：2026-12-21
- 引擎路径：`D:\godot\Godot_v4.2.2-stable_win64_console.exe`
- 引擎版本：`4.2.2.stable.official.15073afe3`
- Python 路径：`C:\Users\Lee\miniconda3\python.exe`（`Python 3.13.12`）
- Git 路径：`D:\Git\cmd\git.exe`（`git version 2.53.0.windows.2`）
- 渲染设备（窗口测试）：`Vulkan API 1.4.351 - Forward+ - NVIDIA GeForce GTX 1660 Ti`
- 原始日志位置：`test_outputs/step1_baseline/logs/`（已被 `.gitignore` 忽略，不入库）

---

## 一、Step 0 导入退出码现象与空工程对照实验

在 Step 0 执行工程导入检查时，发现 **Godot 4.2.2 Windows 控制台版本在 `--headless --quit` 与 `--headless --import` 模式下，即使没有任何脚本错误，进程退出码仍返回 `1`**：

| 命令 | 退出码 | stderr 关键内容 |
| :--- | :---: | :--- |
| `Godot_v4.2.2-stable_win64_console.exe --headless --quit --path d:\rougelike` | `1` | （空） |
| `Godot_v4.2.2-stable_win64_console.exe --headless --import --path d:\rougelike` | `1` | 2 条已知无害编辑器警告（见下） |
| 空工程对照（仅 3 行 `project.godot`）`--headless --import` | `1` | （空） |
| 测试脚本对照 `verify_m321_chain_accounting.gd`（显式 `quit(0)`） | `0` | 仅 `WARNING: ObjectDB instances leaked at exit` |

已知的 2 条无害 headless 编辑器警告（后续在 `tools/run_tests.py`、`Dockerfile` 和 CI 中加入白名单，不当作错误）：

1. `WARNING: Custom cursor shape not supported by this display server.`
2. `WARNING: 项目设置中启用了 blend 文件的导入，但是编辑器设置中没有配置 Blender 的路径。不会导入 blend 文件。`

**处理策略**：`tools/run_tests.py --import-first`、`Dockerfile` 与 `.github/workflows/tests.yml` 中的导入步骤**不以退出码判定成败**，改为扫描 stdout/stderr 是否存在 `SCRIPT ERROR`、`Parse Error`、`Failed to load` 或未加白名单的 `ERROR:`。

---

## 二、全部 17 个测试脚本实测基线表

统一调用前缀（窗口测试去掉 `--headless`）：
`D:\godot\Godot_v4.2.2-stable_win64_console.exe [--headless] --fixed-fps 60 --path D:\rougelike --script <脚本> [-- <参数>]`

### 2.1 门禁类（13 个脚本，共 18 次主批次调用 + 1 次拆分补跑）

| # | 名称 | 脚本与参数 | 退出码 | 耗时 (s) | `[PASS]` | `[FAIL]` | stderr / 告警 | 关键输出摘要 |
| :-: | :--- | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| 1 | `verify_bugfix_m25` | `res://tests/verify_bugfix_m25.gd` | `0` | 1.70 | 25 | 0 | ObjectDB leak warning | `25 checks, 0 failures` |
| 2 | `verify_m3` | `res://tests/verify_m3.gd` | `0` | 1.90 | 54 | 0 | ObjectDB leak warning | `54 checks, 0 failures` |
| 3 | `verify_m321_chain_accounting` | `res://tests/verify_m321_chain_accounting.gd` | `0` | 2.17 | 8 | 0 | ObjectDB leak warning | `8 checks, 0 failures` |
| 4 | `verify_m32_p1_hud` | `res://tests/verify_m32_p1_hud.gd` | `0` | 1.80 | 43 | 0 | ObjectDB leak warning | `43 checks, 0 failures` |
| 5 | `verify_m32_p1_pause` | `res://tests/verify_m32_p1_pause.gd` | `0` | 3.01 | 83 | 0 | ObjectDB leak warning | `83 checks, 0 failures` |
| 6 | `verify_m32_p2_focus_p08` | `res://tests/verify_m32_p2_focus_p08.gd` | `0` | 8.39 | 82 | 0 | 无 | `obj_delta_r3_r10=-9 node_delta_r3_r10=0 orphan_r10=0`；`82 checks, 0 failures` |
| 7 | `verify_p0` | `res://tests/verify_p0.gd` | `0` | 2.01 | 30 | 0 | ObjectDB leak warning | `30 checks, 0 failures` |
| 8 | `verify_p1` | `res://tests/verify_p1.gd` | `0` | 2.21 | 58 | 0 | 无 | `58 checks, 0 failures` |
| 9 | `verify_p2_features` | `res://tests/verify_p2_features.gd` | `0` | 2.19 | 44 | 0 | ObjectDB leak warning | `44 checks, 0 failures` |
| 10 | `verify_six_forms_boss` | `res://tests/verify_six_forms_boss.gd -- --runs=5 --seed=17` | `0` | 7.95 | 38 | 0 | ObjectDB leak warning | `38 checks, 0 failures`；胜率：红/蓝/红蓝/红紫/蓝紫均 `5/5`，`purple_t2` 为 `2/5` |
| 11a | `verify_m32_natural_full_run_hammer` | `res://tests/verify_m32_natural_full_run.gd -- hammer 31` | `0` | 28.80 | 0\* | 0 | ObjectDB leak warning | `outcome=VICTORY` `form=red_purple_t2` `kills=629` `max_chain=13` `VICTORY_MENU_REPLAY at_menu=true start2_clean=true form_ok=true phases_ok=true` |
| 11b | `verify_m32_natural_full_run_purple` | `res://tests/verify_m32_natural_full_run.gd -- purple 17` | `0` | 29.53 | 0\* | 0 | ObjectDB leak warning | `outcome=VICTORY` `form=purple_t2` `kills=642` `max_chain=6` `VICTORY_MENU_REPLAY ... form_ok=true phases_ok=true` |
| 11c | `verify_m32_natural_full_run_blue` | `res://tests/verify_m32_natural_full_run.gd -- blue 17` | `0` | 29.73 | 0\* | 0 | 无 | `outcome=VICTORY` `form=blue_t2` `kills=647` `max_chain=10` `VICTORY_MENU_REPLAY ... form_ok=true phases_ok=true` |
| 11d | `verify_m32_natural_full_run_defeat_loop` | `res://tests/verify_m32_natural_full_run.gd -- defeat_loop 17` | `0` | 6.25 | 0\* | 0 | ObjectDB leak warning | `outcome=DEFEAT` `kills=130` `DEFEAT_LOOP_UI go_vis=true retry_ok=true pause_ok=true menu_ok=true` |
| 12a | `verify_m32_wave45_abc_A_g1` | `res://tests/verify_m32_wave45_abc.gd -- --mode=A --group=1 --out=...` | `0` | 157.01 | 0\* | 0 | ObjectDB leak warning | `waves_A.csv rows=18`；`WAVE45 AC DONE mode=A group=1 failures=0` |
| 12b | `verify_m32_wave45_abc_A_g3` | `res://tests/verify_m32_wave45_abc.gd -- --mode=A --group=3 --out=...` | **`1`** | 153.19 | 0\* | 0 | 无 | **`GROUP3_AUDIT_FAILURES=7`**；Mode A 下 10 个端口审计中有 7 个在波次结束时 `remP=2..4`（详见第 4 节） |
| 12c | `verify_m32_wave45_abc_C_all` | `res://tests/verify_m32_wave45_abc.gd -- --mode=C --group=all --out=...` | `TIMEOUT` | 360.02 | 0\* | 0 | 无 | 360s 超时前已写出 `waves_C.csv (18行)`、`causal_C.csv (6行)` 及 holdout 前 17/18 行 |
| 12d | `verify_m32_wave45_abc_C_g3`（补跑） | `res://tests/verify_m32_wave45_abc.gd -- --mode=C --group=3 --out=...` | `0` | 152.18 | 0\* | 0 | ObjectDB leak warning | `holdout_C.csv rows=18`；**`GROUP3_AUDIT_FAILURES=0`**；10/10 端口审计 `ok=true`、`remP=0` |
| 13 | `verify_m321_w5_causal_C480` | `res://tests/verify_m321_w5_causal.gd -- --mode=C --protocol=formal --hitstop=isolated --seeds=17,31,59 --tag=C480 --out=...` | `0` | 48.72 | 0\* | 0 | ObjectDB leak warning | `WROTE_W5_CAUSAL ... failures=0` |

> **说明（\*）**：10 个标准断言门禁脚本合计 **`465` 条 `[PASS]`、`0` 条 `[FAIL]`、`0` 条 `ERROR:`/`SCRIPT ERROR`**。带 `*` 的 3 个脚本（`verify_m32_natural_full_run`、`verify_m32_wave45_abc`、`verify_m321_w5_causal`）**不打印字面量 `[PASS]` 标签**，而是输出结构化完成标记并按退出码 `0/1/2` 判定。

### 2.2 实验 / 报告类（3 个脚本）

| # | 名称 | 脚本与参数 | 退出码 | 耗时 (s) | stderr / 告警 | 关键输出摘要 |
| :-: | :--- | :--- | :---: | :---: | :--- | :--- |
| 14 | `verify_m321_w4_detour` | `res://tests/verify_m321_w4_detour.gd -- --mode=C --seeds=17,31,59 --out=...` | `0` | 91.47 | 无 | `WROTE_W4_DETOUR ... rows=12` |
| 15a | `verify_m32_six_forms_w45_economy` | `res://tests/verify_m32_six_forms_w45_economy.gd -- --out=...` | `TIMEOUT` | 360.03 | 无 | 360s 超时前已输出 44 行 `ECON_ROW` |
| 15b | `verify_m32_six_forms_w45_economy`（900s 补跑） | 同上，`--out=...\economy_900s` | `0` | 735.46 | ObjectDB leak warning | `WROTE_ECONOMY_CSV ... rows=88` |
| 16 | `verify_p2_wave45_ab` | `res://tests/verify_p2_wave45_ab.gd` | `0` | 38.18 | 无 | `P2-11 A/B COMPARISON COMPLETE (18 trials)` |

### 2.3 需要窗口类（1 个脚本，含 `--headless` 拒绝验证）

| # | 名称 | 模式 | 退出码 | 耗时 (s) | stderr / 告警 | 关键输出摘要 |
| :-: | :--- | :---: | :---: | :---: | :--- | :--- |
| 17a | `verify_visual_and_perf` | `--headless` 探测 | `2` | 0.99 | 无 | 检测到 `DisplayServer == "headless"` 后按预期退出码 `2` 拒绝执行 |
| 17b | `verify_visual_and_perf` | 窗口渲染 | `0` | 16.07 | 无 | 生成 **23 张** PNG（1280×720 与 1920×1080），`err=0`；A-B-B-A 性能基准完成（见下） |

**窗口模式 A-B-B-A 性能基准（70 敌 + 100 碎片，`n=180` 帧/阶段）**：

| 阶段 | `enabled`（连锁预览开启） | `P50` | `P95` |
| :-: | :---: | :---: | :---: |
| A1 | `false` | `8.649 ms` | `9.689 ms` |
| B1 | `true` | `9.153 ms` | `10.093 ms` |
| B2 | `true` | `9.714 ms` | `10.545 ms` |
| A2 | `false` | `9.266 ms` | `11.006 ms` |

---

## 三、分类核对与输出格式发现

与根据代码推断的三类划分对比：

- **完全一致**：13 个门禁类、3 个实验/报告类、1 个需要窗口类，退出码语义均符合预期（`verify_visual_and_perf` 在 `--headless` 下正确返回 `2`）。
- **重要格式差异（防“假通过”检查需关注）**：
  - `verify_m32_natural_full_run.gd`、`verify_m32_wave45_abc.gd`、`verify_m321_w5_causal.gd` 3 个门禁脚本**不输出字面量 `[PASS]`**，分别以 `VICTORY_MENU_REPLAY ...` / `DEFEAT_LOOP_UI ...`、`M3.2.1 WAVE45 AC DONE ... failures=0`、`WROTE_W5_CAUSAL ... failures=0` 作为结构化完成标记。
  - 在 `tools/test_manifest.json` 中，这 3 个脚本单独声明了 `pass_pattern`（并标注 `pass_pattern_note`），其余 10 个标准门禁脚本严格使用默认的 `\[PASS\]` 检查；同时 `tools/run_tests.py` 提供 `--strict-pass-tag` 开关以审计字面量 `[PASS]` 一致性。
- **超时基线发现**：`verify_m32_wave45_abc --mode=C --group=all`（3 组串联 >360s）和 `verify_m32_six_forms_w45_economy`（实测 `735.46s`）超过 360s 默认上限；在 `tools/test_manifest.json` 中已拆分 `wave45_abc` 为按组运行（各 `300s`），并将 `economy` 设为 `1200s`。

---

## 四、发现的问题清单（需本人决定，未修改任何游戏代码或 `tests/`）

1. **Mode A Group 3 端口审计 `remP=2..4` 失败（真实退出码 `1`）**：
   - 现象：`verify_m32_wave45_abc.gd --mode=A --group=3` 在 10 个端口审计中有 7 个在波次结束瞬间 `_pending_spawns` 仍残留 `2~4` 个待落点条目，触发 `GROUP3_AUDIT_FAILURES=7`；而 Mode C（`--mode=C --group=3`）为 `0` 失败（10/10 `remP=0`）。
   - 原因判断：原连续刷怪模式（Mode A）在波次尾声仍持续向预警队列压入新刷怪条目，直到 `stop_wave()` 之前尚未消耗完；Mode C 采用分段预设事件预算，尾声留白可排空。
   - 建议：决定是否在 `TestSpawner.gd` 的 Mode A 尾声停止继续入队，或在审计中区分“波次结束前已入队待取消数”。
2. **`purple_t2` 在 Boss 专项夹具胜率为 `2/5`**：
   - 现象：`verify_six_forms_boss.gd --runs=5 --seed=17` 中，红/蓝/红蓝/红紫/蓝紫均为 `5/5`，`purple_t2` 为 `2/5`（机制断言本身 `38/38` 通过）。
   - 原因判断：属已有数值/AI 表现特征（如紫系自爆小虫依赖近身/病毒结算且不含红系消弹与蓝系高机动），非崩溃或断言错误。
3. **Headless 模式下 `WARNING: ObjectDB instances leaked at exit`**：
   - 现象：多数 headless 测试退出时在 stderr 打印 1 行 `ObjectDB instances leaked at exit`（来自 Dummy 音频驱动下 `AudioStreamWAV`/播放线程资源），不含 `ERROR:`/`SCRIPT ERROR`。
   - 建议：若后续需彻底静默，可检查 `AudioManager.gd` 在 `_exit_tree()` 中显式清理池化播放器与流引用。
4. **Windows 控制台下 `verify_m32_natural_full_run` 中文端口名乱码**：
   - 现象：`ports=["锟斤拷..."]`（仅影响日志文本显示，不影响 `VICTORY`/`DEFEAT` 判定）。
   - 原因判断：Windows 控制台 stdout 编码差异（UTF-8/GBK）。
5. **3 个门禁脚本未统一输出字面量 `[PASS]`**：
   - `verify_m32_natural_full_run.gd`、`verify_m32_wave45_abc.gd`、`verify_m321_w5_causal.gd` 目前使用自定义结构化行，建议后续可补充统一 `[PASS]`/`[FAIL]` 汇总行。
6. **`verify_p2_wave45_ab.gd` 内嵌中文端口名存在编码乱码**：
   - 在读取文件头时可见 `port_name` 字符串已呈 UTF-8 误解码字形（如 `鍧囪　...`），但不影响数值对照实验逻辑。
7. **Boss 战顶部 HUD 文字轻微被 Boss 顶部光环穿过**：
   - 在 `after_boss_p2_1280.png` 中，`BossPanel` 已按设计避让到底部，但顶部居中的 `WAVE 6/6 · [BOSS 决战]` 标签在 Boss 处于极高位置时会与其白金光环重叠；属轻微视觉瑕疵，未修改。

---

## 五、Step 3 `tools/run_tests.py` 批量运行器复验对比

使用 `C:\Users\Lee\miniconda3\python.exe tools\run_tests.py --godot D:\godot\Godot_v4.2.2-stable_win64_console.exe --import-first --jobs 4 --category all --out test_outputs\step3_runner_win` 复验：

- **导入检查**：`status=OK exit_code=1 (ignored per policy) t=10.38s errors=0 whitelisted_warnings=2`。
- **汇总结果**：`total=22 (PASS=17, FAIL=1, DATA=3, SKIPPED=1)`，运行器退出码 `1`（唯一失败门禁为基线已确认失败的 `verify_m32_wave45_abc_A_g3`）。
- **与 Step 1 基线逐项对比**：全部 22 项的退出码、状态、`[PASS]`/`[FAIL]` 计数均 **100% 一致**（10 个标准门禁脚本合计 `465` 条 `[PASS]`、`0` 条 `[FAIL]`；`verify_m32_six_forms_w45_economy` 调整为 `timeout_sec=1200` 后在 `831.61s` 完整结束并输出 `DATA`）。
- **并行开销说明**：`--jobs 4` 时单任务墙钟耗时较串行增加约 35%–50%（如 `A_g1` 由 `157.01s` 变为 `235.16s`），但整套 22 项总墙钟耗时压缩至 `18m23s`。
- **防假通过专项实测**：
  - 合成假 Godot 脚本单测：`ERROR` / `EMPTY` / `CRASH` / `NONDETERMINISTIC` / `FAIL` / `PASS` 六类判定全部精准命中。
  - `--repeat 2` 确定性复验：`verify_m321_chain_accounting` 两次运行退出码与归一化哈希完全一致，判定 `PASS`（退出码 `0`）。
  - `--strict-pass-tag` 严格标签检查：对无字面量 `[PASS]` 的 `verify_m32_natural_full_run_defeat_loop` 实测判定为 `EMPTY`（退出码 `1`，`rc=0, PASS=0, FAIL=0`）。

---

## 六、Step 4 Docker Linux 跨平台门禁对比

- 镜像：`compile-singularity-test`（基于 `debian:bookworm-slim` + 官方 `Godot_v4.2.2-stable_linux.x86_64.zip`，版本 `4.2.2.stable.official.15073afe3`）
- Docker 守护进程：`29.7.2 / linux`（WSL2 模式）
- 执行命令：`docker run --rm -v "D:\rougelike\test_outputs\step4_docker:/out" compile-singularity-test python3 tools/run_tests.py --import-first --category gate --jobs 4 --out /out`
- 汇总结果：`total=18 (PASS=16, FAIL=2)`，`DOCKER_RUN_EXIT=1`，总耗时 `4m59s`。

### 6.1 导入阶段跨平台差异（重大发现）

| 平台 | 退出码 | 日志扫描结果 | 说明 |
| :--- | :---: | :--- | :--- |
| Windows（热缓存 `.godot/`） | `1` | `ok=true, errors=0, wl=2` | 退出码为 `1` 但零错误 |
| Docker Linux（冷启动无 `.godot/`） | `0` | **`ok=false, errors=33, wl=2`** | 退出码为 `0`，但首遍解析 `autoload/GameState.gd` 时因 `.godot/global_script_class_cache.cfg` 尚未生成，报告 33 条 `EvolutionFormData`/`PortNodeData`/`PatchData` Parse Error；随后 18 项测试均能正常加载 `GameState.gd`（`errors=0`） |

> 这一对比直接证明：**不能依赖 Godot `--import` 退出码判定导入成败**（Windows 误报 `1`，Linux 冷导入在 33 条 Parse Error 下仍返回 `0`），必须做日志扫描。

### 6.2 18 项门禁测试逐项对比（Windows vs Docker Linux）

| 名称 | Windows | Docker Linux | 差异说明 |
| :--- | :---: | :---: | :--- |
| `verify_bugfix_m25` | `PASS` (2.32s, 25P) | `PASS` (1.48s, 25P) | 完全一致 |
| `verify_m3` | `PASS` (2.40s, 54P) | `PASS` (1.58s, 54P) | 完全一致 |
| `verify_m321_chain_accounting` | `PASS` (2.88s, 8P) | `PASS` (2.54s, 8P) | 完全一致 |
| `verify_m32_p1_hud` | `PASS` (2.50s, 43P) | `PASS` (1.57s, 43P) | 完全一致 |
| `verify_m32_p1_pause` | `PASS` (3.79s, 83P) | `PASS` (4.09s, 83P) | 完全一致 |
| `verify_m32_p2_focus_p08` | `PASS` (10.46s, 82P) | `PASS` (10.85s, 82P) | 完全一致 |
| `verify_p0` | `PASS` (2.38s, 30P, w=0) | `PASS` (2.05s, 30P, w=1) | 仅 ObjectDB warning 出现与否不同 |
| `verify_p1` | `PASS` (2.37s, 58P) | `PASS` (2.13s, 58P) | 完全一致 |
| `verify_p2_features` | `PASS` (2.57s, 44P) | `PASS` (2.13s, 44P) | 完全一致 |
| `verify_six_forms_boss` | `PASS` (10.79s, 38P, w=1) | `PASS` (9.37s, 38P, w=0) | 仅 ObjectDB warning 出现与否不同 |
| **`verify_m32_natural_full_run_hammer`** | **`PASS`** (43.71s) | **`FAIL`** (45.62s) | **跨平台分叉**：见下 |
| `verify_m32_natural_full_run_purple` | `PASS` (44.59s, w=1) | `PASS` (45.91s, w=0) | 仅 ObjectDB warning 出现与否不同 |
| `verify_m32_natural_full_run_blue` | `PASS` (45.58s) | `PASS` (48.57s) | 完全一致 |
| `verify_m32_natural_full_run_defeat_loop` | `PASS` (8.44s) | `PASS` (7.68s) | 完全一致 |
| `verify_m32_wave45_abc_A_g1` | `PASS` (235.16s) | `PASS` (248.08s) | 完全一致 |
| `verify_m32_wave45_abc_A_g3` | `FAIL` (231.58s) | `FAIL` (236.29s) | 两平台均真实失败（Mode A 尾声 `remP`） |
| `verify_m32_wave45_abc_C_g3` | `PASS` (231.87s) | `PASS` (237.96s) | 完全一致 |
| `verify_m321_w5_causal_C480` | `PASS` (72.66s) | `PASS` (89.54s) | 完全一致 |

**`verify_m32_natural_full_run_hammer`（seed=31）跨平台分叉明细**：

- Wave 1 完全相同（`spawned=28, kills=26, e=[10, 1, 4]`），Wave 2 一阶进化时刻相同（`t=38.8s, form=red_t1`）。
- **Wave 2 末首次分叉**（同样 `spawned=75, kills=89`）：
  - Windows：`e=[11, 0, 0]`, `dets=13`, `maxchain=12` → Wave 3 进化为 `red_purple_t2`（`t2=96.1s`），`form_ok=true`，最终 `VICTORY`（`PASS`）。
  - Docker Linux：`e=[9, 0, 0]`, `dets=9`, `maxchain=10` → Wave 3 进化为 `red_t2`（`t2=116.2s`），虽仍击败 Boss（`outcome=VICTORY, phases_ok=true, kills=609, max_chain=16`），但因形态与预期 `red_purple_t2` 不符，判定 **`form_ok=false` / `FAIL`**。
- 原因判断：跨平台浮点运算/定时器微小差异在长时间实时自动战斗中导致个别帧引爆或拾取顺序偏移，进而滚雪球影响了补丁/端口/形态进化路径；未修改任何游戏代码或测试脚本。
- GitHub Actions CI 工作流（`.github/workflows/tests.yml`）已完成编写，但**未在 GitHub Actions 线上实测**（按约束未推送远程仓库）。

### 6.3 其他发现

- `test_outputs/` 目录未放置 `.gdignore`，因此 Godot 导出时会把 `test_outputs/` 下产生的 `.csv` 作为项目资产触发 `reimport`（不影响导出成功，且 `export_presets.cfg` 已设置 `exclude_filter` 排除）。已在第二轮 Task E 中补上 `.gdignore`。

### 6.4 `hammer` 跨平台分叉逐帧定位（Task C）

使用从 `verify_m32_natural_full_run.gd` 复制到仓库外临时目录并埋点的 `trace_hammer.gd`（未改动 `tests/`），在 Windows 与 Docker Linux 上以相同 `--fixed-fps 60` 与种子 `31` 记录 Waves 1–3 每帧状态并逐行比对：

- **前 3,000 帧完全一致**（行 1～3053）：截至 `f=3000`（`t=41.64583s`, `w=2`, `px=-433.008`, `py=-168.759`, `hp=120.0`, `e=0/0/0`, `k=28`, `ne=7`, `nf=0`, `sp=6.6292`, `st=0.1010`, `rng=-1898171310519142864`, `eh=1526393994`），双平台每个字段**完全相同**。
- **首分叉帧**：**`f=3001`（行 3054）**，`EV f=2320 EVO red_t1` 之后处于 `0.25×` 慢动作期间：
  - `f=3001` 变化字段：`px`（`WIN=-434.200` vs `LNX=-437.775`）与敌群位置哈希 `eh`（`WIN=4154767406` vs `LNX=3228603867`）。
  - 紧接的 `f=3002`（行 3055）直接揭示原因：
    - Windows：`t: 41.65000 -> 41.65417`（`Δt = 0.00417 = 0.25 × 1/60s`，**仍在 `0.25×` 慢动作中**，直至 `f=3007` 仍为 `0.25×`）。
    - Docker Linux：`t: 41.65000 -> 41.66667`（`Δt = 0.01667 = 1/60s`，**已恢复 `1.0×` 正常时间流速**）。
- **根因定位（精确到代码行）**：`scenes/main/Main.gd:168-177` 的 `_on_hitstop_requested()` 使用**真实墙钟微秒 `Time.get_ticks_usec()`** 计算慢动作/顿帧恢复时刻（`_timescale_restore_usec`）。即便开启 `--fixed-fps 60`，Windows 与 Docker Linux 跑完相同帧数所需的**真实墙钟耗时**不同，导致 `Engine.time_scale` 从 `0.25` 恢复为 `1.0` 的那一帧发生偏移（`f=3001` vs 更晚），进而改变该帧位移、波次刷怪相位、后续补丁选择（`WIN: ["P04", "P05"]` vs `LNX: ["P04", "P08"]`）及端口/二阶形态路径。
- **已排除方向**：非浮点三角函数误差、非物理 `move_and_slide` 跨平台差异、非 `RandomNumberGenerator` 序列差异（`f=3000` 前 `rng` 与全部坐标完全一致）。
- **处置方式**：本轮未授权修改 `Main.gd` 顿帧计时逻辑；按要求在 `tools/test_manifest.json` 中仅对 `linux` 平台为 `verify_m32_natural_full_run_hammer` 标注 `expected_fail`（`XFAIL`），Windows 仍作为正常门禁；若后续改为基于模拟帧/累加 `delta`（忽略时间缩放）或测试中隔离墙钟顿帧，即可彻底消除该竞态。
- **补充观察**：本次 `trace_hammer.gd` 复测中 Linux 虽在 `f=3001` 分叉（`P08` + `剧紫蠕虫巢穴`），但最终仍进化为 `["red_t1", "red_purple_t2"]`，进一步证实这是墙钟速度与固定步长竞态（可能偶发 `XPASS` 并触发运行器非零提醒）。

---

## 七、第二轮修复后全量复验结果（Task F）

完成 B（`TestSpawner.gd` 方案 ①-b）、C（`XFAIL`/`XPASS` + `hammer` 逐帧定位）、D（内置子集化 `NotoSansSC-Subset.otf` 345.8 KB + `check_glyphs.py`）、E（两遍 `--import-first` + `.gdignore`）后的全量实测结果：

### 7.1 导入与门禁汇总

| 平台 | 两遍导入 (`pass1_errors → pass2_errors`) | 门禁结果 | 运行器退出码 | 备注 |
| :--- | :---: | :---: | :---: | :--- |
| Windows 本机（`final_win_gate`） | `0 → 0`（`OK`, `pass2_rc=1` 忽略） | **`18/18 PASS`** | **`0`** | `A_g3` 修复后通过；10 个断言脚本合计 `465/465` |
| Docker Linux（`final_docker_gate`） | `37 → 0`（`OK`, `pass2_rc=0` 忽略） | **`17 PASS + 1 XPASS`** | `1`（提醒） | **实际 18/18 全部通过**；`hammer` 因 `Main.gd:169` 墙钟竞态本次通过，运行器按设计触发 `XPASS` 非零提醒 |
| Windows 窗口（`final_win_windowed`） | — | **`1/1 PASS`** | **`0`** | 生成 `23` 张 PNG（`1280×720` / `1920×1080`），`err=0` |

### 7.2 字体与 Web 验证

- 字形覆盖：`tools/check_glyphs.py --font assets/fonts/NotoSansSC-Subset.otf --include-tests` → `767` 唯一字符（`654` CJK 汉字），**`Missing chars: 0`**（子集大小 `354,080` 字节 / `345.8 KB`，原始 `16,437,364` 字节）。
- 桌面 HUD 回归：`verify_m32_p1_hud.gd` 无头 `43/43 PASS`、窗口双分辨率（`1280×720` + `1920×1080`）`80/80 PASS`，零新增重叠。
- Web 浏览器复验（`http://127.0.0.1:8060/index.html`）：主菜单与 Wave 1 HUD 中文全部清晰无豆腐块，零 WebGL / JS / 脚本错误；Glow 在 Compatibility 渲染器下偏弱（已知引擎限制，未改动渲染器）。
- 最终发布包：`build/CompileSingularity_windows.zip` = **`25.03 MB`**（`26,241,708` B）；`build/CompileSingularity_web.zip` = **`8.08 MB`**（`8,477,391` B，`index.html` 在根目录，无 `.import`）。

### 7.3 换装 Noto Sans SC 后 A-B-B-A 性能基准（`final_win_windowed`）

| 阶段 | `enabled`（连锁预览） | `P50` | `P95` |
| :-: | :---: | :---: | :---: |
| A1 | `false` | `10.931 ms` | `14.008 ms` |
| B1 | `true` | `13.316 ms` | `19.253 ms` |
| B2 | `true` | `11.391 ms` | `20.266 ms` |
| A2 | `false` | `11.260 ms` | `15.225 ms` |

---

## 八、`Main.gd` 顿帧计时根治与双端 `18/18 PASS`（Decision 1 闭环）

为消除 `hammer` 在 Docker Linux 上因墙钟竞态导致的偶发 `XPASS` / 分叉，按以下方案完成根治并移除 `tools/test_manifest.json` 中 `hammer` 的 `linux expected_fail` 特例（保留 `tools/run_tests.py` 中的 `XFAIL`/`XPASS` 通用机制）：

- **代码改动（仅 `scenes/main/Main.gd`）**：将 `_on_hitstop_requested` 与 `_process` 中的墙钟 `Time.get_ticks_usec()` 替换为确定性无缩放步长递减（`unscaled_delta = delta / maxf(Engine.time_scale, 0.001)`），并在 `_ready` / `_exit_tree` / `restart_run` / `return_to_main_menu` / `_on_wave_cleared` / `_on_boss_defeated` 全部归零 `_timescale_remaining` 与恢复 `Engine.time_scale = 1.0`。
- **修复后逐帧追踪对比（`trace_hammer.gd`）**：
  - Windows 与 Docker Linux 均输出 **精确一致的 `8,314` 行**，进化历史（`["red_t1", "red_purple_t2"]`）、补丁选择（`["P04", "P08", "P01"]`）、端口选择（`["赤红纯度主干 · W2", "剧紫蠕虫巢穴 · W3", "蓝紫棱镜缓存 · W4"]`）**100% 一致**，不再于 `f=3001` 跳出慢动作。
- **双端全量 18 项门禁终验（均无特例、`tests/` 零改动）**：

| 平台 | 两遍导入 (`pass1 → pass2`) | 门禁结果 | 耗时 | 退出码 |
| :--- | :---: | :---: | :---: | :---: |
| Windows 本机（`final2_win_gate_clean`） | `0 → 0`（`OK`, `pass2_rc=1` 忽略） | **`18/18 PASS`** | `4m18s` | **`0`** |
| Docker Linux（`final2_docker_gate`） | `37 → 0`（`OK`, `pass2_rc=0` 忽略） | **`18/18 PASS`** | `6m37s` | **`0`** |
| Windows 窗口 HUD（`verify_m32_p1_hud.gd`） | — | **`80/80 PASS`** | — | **`0`** |

- *并发提示*：此前将 Windows 4 并发与 Docker 4 并发同时跑（合计 8 个 Godot 实例抢 CPU）曾导致 Windows 侧 `A_g1`/`A_g3` 擦边触发 `300s` 超时；单独执行后分别在 `197.94s` 与 `194.87s` 稳定通过。
- **更新后发布包**：`build/CompileSingularity_windows.zip` = `26,241,015` B（`25.03 MB`）；`build/CompileSingularity_web.zip` = `8,476,698` B（`8.08 MB`，无 `.import`）；导出全程 `WIN_EXPORT_EXIT=0`、`WEB_EXPORT_EXIT=0`，零 `reimport`、零 `ERROR`。

---

## 九、`v1.0-oscilloscope` 视听重构与平衡终验

完成 80 年代模拟矢量示波器全套界面重构（主菜单、战斗 HUD、整备页、暂停页、胜利锁相 / 失败坍缩结算页）、15 轨 Ogg Vorbis 同步动态配乐（`4.12 MB`）、独立 SFX/BGM 静音与模拟滤波音效、三色异形碎片与高反差敌方弹幕/前摇、Boss（`3200 HP` / `200~290px` 碎片剥落）与紫怪（`22 HP` / `270 px/s` / `95px` 滑行自爆）平衡后的全量终验结果：

- **字体子集覆盖**：`assets/fonts/NotoSansSC-Subset.otf` = **`342,252` B（`334.2 KiB`，`910` 字形）**，`tools/check_glyphs.py --include-tests` → `739` 唯一字符（`628` CJK 汉字），**`Missing chars: 0`**（`exit=0`）。
- **Docker 镜像修复**：`Dockerfile` 补齐 `default_bus_layout.tres`；冷启动验证覆盖全部 15 个 `.ogg`、`default_bus_layout.tres` 与 `ScopeGlass.gdshader`。
- **导出排除项**：`export_presets.cfg` 排除列表新增 `assets/audio/README.md`。
- **双端 18 项门禁终验（均无 `expected_fail` 特例，顺序独立执行避免 CPU 争用）**：

| 平台 | 两遍导入 (`pass1 → pass2`) | 门禁结果 | 耗时 | 退出码 |
| :--- | :---: | :---: | :---: | :---: |
| Windows 本机（`win_gate`） | `0 → 0`（`OK`, `pass2_rc=1` 忽略, `43.46s`） | **`18/18 PASS`**（`465/465` 断言） | `4m22s` | **`0`** |
| Docker Linux 冷启动（`docker_gate`） | `71 → 0`（`OK`, `pass2_rc=0` 忽略, `15.72s`） | **`18/18 PASS`**（`465/465` 断言） | `3m43s` | **`0`** |
| Windows 窗口 HUD（`verify_m32_p1_hud.gd`） | — | **`80/80 PASS`** | — | **`0`** |

- **双端确定性一致（Windows 与 Docker Linux 逐项完全相同）**：
  - `hammer`（seed=31）：`VICTORY`, `t1=42.0`, `t2=94.7`, `p2=255.3`, `p3=264.6`, `boss_dur=27.1s`, `total_t=272.2s`, `kills=613`, `max_chain=18`, `hp=145/145`
  - `purple`（seed=17）：`VICTORY`, `t1=49.1`, `t2=80.0`, `p2=256.7`, `p3=265.0`, `boss_dur=28.5s`, `total_t=273.6s`, `kills=696`, `max_chain=41`, `hp=125/125`
  - `blue`（seed=17）：`VICTORY`, `t1=40.7`, `t2=57.5`, `p2=250.2`, `p3=256.3`, `boss_dur=17.0s`, `total_t=262.1s`, `kills=657`, `max_chain=15`, `hp=125/125`
  - `verify_six_forms_boss`（零补丁/纯绕圈不躲弹/不吃球，`38/38` 机制断言通过）：`red_t2=5/5`, `blue_t2=5/5`, `red_blue_t2=5/5`, `red_purple_t2=4/5`, `purple_t2=1/5`, `blue_purple_t2=0/5`（合计 `20/30`）。
- **GTX 1660 Ti A-B-B-A 性能基准（70 敌 + 100 碎片，`n=180` 帧/阶段）**：

| 阶段 | `enabled`（连锁预览） | `P50` | `P95` |
| :-: | :---: | :---: | :---: |
| A1 | `false` | `9.462 ms` | `14.054 ms` |
| B1 | `true` | `10.428 ms` | `13.285 ms` |
| B2 | `true` | `10.708 ms` | `14.142 ms` |
| A2 | `false` | `9.782 ms` | `14.089 ms` |

- **最终发布包（`build/`，未入库）**：
  - `build/CompileSingularity_windows.zip` = **`30,427,859` B（`29.02 MB`）**，`2` 个文件，`WIN_EXPORT_EXIT=0`。
  - `build/CompileSingularity_web.zip` = **`12,663,542` B（`12.08 MB`）**，`9` 个文件（`index.html` 在根目录，`0` 个 `.import`），`WEB_EXPORT_EXIT=0`。


