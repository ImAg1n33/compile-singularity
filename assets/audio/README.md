# 《代号：编译奇点》音效替换清单

## 如何替换

1. 把选好的短音效放进本目录 `res://assets/audio/`。按下表的英文小写文件名保存，保留一个扩展名。
2. 在 Godot 4.2.2 打开项目，等文件系统面板完成导入，再重启游戏。已导出的版本需要重新导出。
3. 同名资源优先读取 Ogg Vorbis，其次为 WAV。两者都没有就使用内置合成音。可以只换其中一项，移走该项的两个文件后重启即可恢复默认。

建议先试 `explosion.ogg`、`pickup.ogg`、`ui_click.ogg`、`hit.ogg`、`shoot_blank.ogg`。短音效适合单声道 Ogg Vorbis 或 16 位 PCM WAV，避免文件头部留白和尾部过长。连爆建议使用 0.15–0.30 秒的干净单次爆炸，避免预先叠加多重爆炸或升调。游戏会自行调整音高和音量。使用 CC0 素材时建议在自己的素材库保留原始来源与授权记录。

## 23 个可替换音效

| 优先文件 | 备选文件 | 触发场景 | 总线 |
|---|---|---|---|
| `ui_click.ogg` | `ui_click.wav` | 按钮确认、解除静音、选择补丁及普通端口 | `SFX_UI` |
| `pickup.ogg` | `pickup.wav` | 碎片吸收 | `SFX_UI` |
| `detonate_empty.ogg` | `detonate_empty.wav` | 引爆范围内没有目标 | `SFX_UI` |
| `evolve.ogg` | `evolve.wav` | 形态编译 | `SFX_UI` |
| `singularity.ogg` | `singularity.wav` | 奇点超频 | `SFX_UI` |
| `boss_laser_warn.ogg` | `boss_laser_warn.wav` | Boss 激光与冲锋预警 | `SFX_UI` |
| `boss_phase.ogg` | `boss_phase.wav` | Boss 进场提示、阶段切换 | `SFX_UI` |
| `wave_clear.ogg` | `wave_clear.wav` | 波次结束 | `SFX_UI` |
| `victory.ogg` | `victory.wav` | 胜利 | `SFX_UI` |
| `defeat.ogg` | `defeat.wav` | 失败 | `SFX_UI` |
| `shoot_blank.ogg` | `shoot_blank.wav` | 空白核心开火 | `SFX_Weapon` |
| `shoot_red.ogg` | `shoot_red.wav` | 红系斩击 | `SFX_Weapon` |
| `shoot_blue.ogg` | `shoot_blue.wav` | 蓝系激光、Boss 弹幕 | `SFX_Weapon` |
| `shoot_purple.ogg` | `shoot_purple.wav` | 紫系病毒弹 | `SFX_Weapon` |
| `boomerang.ogg` | `boomerang.wav` | 回环锯波发射 | `SFX_Weapon` |
| `hit.ogg` | `hit.wav` | 敌人受击、消弹 | `SFX_Weapon` |
| `player_hit.ogg` | `player_hit.wav` | 玩家受击 | `SFX_Weapon` |
| `enemy_die.ogg` | `enemy_die.wav` | 敌人死亡 | `SFX_Weapon` |
| `shield_block.ogg` | `shield_block.wav` | 护盾抵挡 | `SFX_Weapon` |
| `boss_laser_fire.ogg` | `boss_laser_fire.wav` | Boss 激光释放、冲锋 | `SFX_Weapon` |
| `explosion.ogg` | `explosion.wav` | 同色碎片连锁与 Boss 击破连爆，内部事件名为 `explode` | `SFX_Explosion` |
| `virus_pop.ogg` | `virus_pop.wav` | 病毒爆破与蠕虫自爆 | `SFX_Explosion` |
| `hammer_slam.ogg` | `hammer_slam.wav` | 雪崩击穿重击与撞击 | `SFX_Explosion` |

## 混音与试听

- 即使外部音频启用了循环导入，音效也只播放一次。游戏会在启动时选定素材，游戏运行中不会自动热更新。
- 武器共用 50 ms 重触发间隔，普通攻击增益为 −18 至 −14 dB。命中、玩家受击与拾取各自节流，避免一个事件掩盖另一个。
- 三类爆炸共享 3 个播放通道。满载时丢弃多余触发，不中断已有声音。按 1、2、3 路并发分别增加 0、约 −3.01、约 −4.77 dB 的衰减。
- 同色连锁第 1 次为 0.82 倍音高，每次增加 0.055，第 13 次起固定为 1.45。爆炸总线先压缩再做 3000 Hz 低通。武器低通为 3800 Hz，主总线限制器上限为 −1.5 dB。
- 主菜单和暂停页的 BGM 按钮可静音配乐，刻度条每格 5%，默认 80%。设置保存在 `user://music.cfg`。「音效」按钮仅控制三路 SFX 总线，与 BGM 独立开关互不影响。
- 配乐位于 [music/](music/)，由[合成工程](../../tools/music/README.md)成组生成。外部 `victory` 或 `defeat` 音效若存在，会替代对应结算乐句，避免两套旋律重叠。默认结算乐句走 BGM 总线。
- 如果放入素材后声音消失，先检查 Godot 导入面板是否显示错误和文件名大小写是否正确。低质量素材本身的失真无法通过总线限制器恢复。
