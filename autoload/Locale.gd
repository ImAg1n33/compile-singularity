extends Node

# Pure GDScript ZH/EN localization table (zero .csv/.translation import dependency).

const STRINGS: Dictionary = {
	# --- Main Menu ---
	&"menu_code": {"zh": "代号：", "en": "CODENAME:"},
	&"menu_title": {"zh": "编译奇点", "en": "COMPILE\nSINGULARITY"},
	&"menu_subtitle": {"zh": "COMPILE SINGULARITY", "en": "OSCILLOSCOPE ROGUELITE"},
	&"menu_start": {"zh": "开始编译", "en": "PLAY"},
	&"menu_settings": {"zh": "设置", "en": "SETTINGS"},
	&"menu_quit": {"zh": "退出游戏", "en": "QUIT"},
	&"menu_controls": {
		"zh": "WASD / 方向键移动     自动射击     ESC 暂停     F1 重开",
		"en": "WASD / ARROWS MOVE   AUTO-FIRE   ESC PAUSE   F1 RESET",
	},
	&"menu_step_1_verb": {"zh": "吸收", "en": "ABSORB"},
	&"menu_step_1_desc": {"zh": "靠近碎片，满槽编译", "en": "Collect shards to compile forms"},
	&"menu_step_2_verb": {"zh": "进化", "en": "EVOLVE"},
	&"menu_step_2_desc": {"zh": "同色再满强化，异色再满融合", "en": "Same color upgrades, cross fuses"},
	&"menu_step_3_verb": {"zh": "引爆", "en": "DETONATE"},
	&"menu_step_3_desc": {"zh": "空格 / 右键，沿同色碎片传导", "en": "Space / RMB chains matching shards"},
	&"menu_ch1": {"zh": "CH-1   近战消弹", "en": "CH-1  SLASH"},
	&"menu_ch2": {"zh": "CH-2   穿透激光", "en": "CH-2  LASER"},
	&"menu_ch3": {"zh": "CH-3   病毒传染", "en": "CH-3  VIRUS"},

	# --- Settings Overlay ---
	&"settings_title": {"zh": "系统设置", "en": "SYSTEM SETTINGS"},
	&"settings_esc_hint": {"zh": "ESC 返回", "en": "ESC TO CLOSE"},
	&"settings_audio_header": {"zh": "音频通道", "en": "AUDIO CHANNELS"},
	&"settings_master": {"zh": "主音量", "en": "MASTER"},
	&"settings_bgm": {"zh": "背景音乐", "en": "BGM"},
	&"settings_sfx": {"zh": "音效", "en": "SFX"},
	&"settings_on": {"zh": "开", "en": "ON"},
	&"settings_off": {"zh": "关", "en": "OFF"},
	&"settings_lang_header": {"zh": "界面语言", "en": "LANGUAGE"},
	&"settings_close": {"zh": "返回", "en": "CLOSE"},
	&"sfx_compat_on": {"zh": "音效：开", "en": "音效：开"},
	&"sfx_compat_off": {"zh": "音效：关", "en": "音效：关"},

	# --- Pause Menu ---
	&"pause_title": {"zh": "系统已暂停  ·  ESC 继续", "en": "PAUSED  ·  ESC TO RESUME"},
	&"pause_form_prefix": {"zh": "当前形态：", "en": "FORM: "},
	&"pause_hp_shield": {
		"zh": "HP: %s   |   过载护盾: %s   |   奇点进度: %s   |   最高连锁: %d",
		"en": "HP: %s  |  SHD: %s  |  OVLD: %s  |  CHAIN: %d",
	},
	&"pause_overload_locked": {"zh": "未解锁（二阶开启）", "en": "LOCKED (TIER 2)"},
	&"pause_patches_none": {"zh": "已安装补丁：无", "en": "PATCHES: NONE"},
	&"pause_patches_header": {"zh": "已安装补丁：\n", "en": "PATCHES:\n"},
	&"pause_resume": {"zh": "继续战斗", "en": "RESUME"},
	&"pause_settings": {"zh": "设置", "en": "SETTINGS"},
	&"pause_restart": {"zh": "重新开始", "en": "RESTART"},
	&"pause_menu": {"zh": "返回主菜单", "en": "MAIN MENU"},

	# --- Battle HUD ---
	&"hud_tier_fmt": {"zh": "[%d阶] %s", "en": "[T%d] %s"},
	&"hud_shield_fmt": {"zh": "盾:%d/%d", "en": "SHD:%d/%d"},
	&"hud_aegis": {"zh": "霸体✓", "en": "AEGIS✓"},
	&"hud_overload_title": {"zh": "过载", "en": "OVLD"},
	&"hud_overload_ready_fmt": {"zh": "满 %d 超频 6s", "en": "%d→6s OC"},
	&"hud_overload_active_fmt": {"zh": "奇点超频 %.1fs", "en": "OVERCLOCK %.1fs"},
	&"hud_stats_boss_fmt": {
		"zh": "WAVE  %02d / %02d     BOSS\n敌  %02d      击杀  %03d",
		"en": "WAVE  %02d / %02d   BOSS\nFOES  %02d    KILLS  %03d",
	},
	&"hud_stats_wave_fmt": {
		"zh": "WAVE  %02d / %02d     %02d:%02d\n敌  %02d / %02d       击杀  %03d",
		"en": "WAVE  %02d / %02d   %02d:%02d\nFOES  %02d / %02d   KILLS  %03d",
	},
	&"hud_detonate_ready": {"zh": "连锁引爆    空格 / 右键    READY", "en": "DETONATE   SPC/RMB   READY"},
	&"hud_detonate_cd_fmt": {"zh": "连锁引爆    空格 / 右键    %.1fs", "en": "DETONATE   SPC/RMB   %.1fs"},
	&"hud_detonate_empty": {"zh": "连锁引爆    320px 内无目标", "en": "NO TARGET (320px)"},
	&"hud_patches_fmt": {"zh": "补丁  %s", "en": "PATCH  %s"},
	&"hud_none": {"zh": "无", "en": "NONE"},
	&"hud_help": {
		"zh": "WASD  移动     ESC  暂停     F1  重开",
		"en": "WASD MOVE   ESC PAUSE   F1 RESET",
	},
	&"hud_tutorial_w1": {
		"zh": "自动索敌     同色再满强化，异色融合     空格 / 右键引爆最近碎片",
		"en": "AUTO-FIRE   SAME COLOR UPGRADES, CROSS FUSES   SPC/RMB DETONATE",
	},
	&"hud_tutorial_t2": {
		"zh": "满阶过载：红→+2临时盾 · 蓝→减CD0.25s/加速 · 紫→追踪飞弹",
		"en": "OVERLOAD: RED +2 SHD · BLUE -0.25s CD/HASTE · VIOLET MISSILE",
	},
	&"hud_banner_compile_fmt": {"zh": "编译成功    %s", "en": "COMPILED    %s"},
	&"hud_banner_singularity": {
		"zh": "奇点超频    6s   伤害 +20%   攻速 +15%",
		"en": "OVERCLOCK   6s   DMG +20%   ASPD +15%",
	},
	&"result_gameover_title": {"zh": "核心信号中断  ·  连接终止", "en": "SIGNAL LOST  ·  LINK TERMINATED"},
	&"result_victory_title": {"zh": "奇点编译完成  ·  网关已突破", "en": "COMPILE COMPLETE  ·  GATEWAY BREACHED"},
	&"result_stats_fmt": {
		"zh": "到达波次: %d/%d   |   最终形态: %s\n总击杀: %d   |   最高连锁引爆: %d   |   存活时长: %02d:%02d",
		"en": "WAVE: %d/%d  |  FORM: %s\nKILLS: %d  |  MAX CHAIN: %d  |  TIME: %02d:%02d",
	},
	&"result_patches_none": {"zh": "已装补丁：无", "en": "PATCHES: NONE"},
	&"result_patches_prefix": {"zh": "已装补丁：", "en": "PATCHES: "},
	&"result_retry": {"zh": "再来一局", "en": "RETRY"},
	&"result_menu": {"zh": "返回主菜单", "en": "MAIN MENU"},

	# --- Intermission UI ---
	&"inter_patch_title_fmt": {
		"zh": "WAVE %d 已清除  ·  编译底层固件补丁",
		"en": "WAVE %d CLEARED  ·  SELECT FIRMWARE PATCH",
	},
	&"inter_patch_sub_fmt": {
		"zh": "步骤 1 / 2  ·  从 %d 枚补丁中选择 1 枚装入（方向键切换 / Enter 确认）",
		"en": "STEP 1 / 2  ·  Pick 1 of %d patches (Arrows / Enter)",
	},
	&"inter_patch_stack_p08_fmt": {
		"zh": "已安装 ×%d（已生效，不叠加半径）",
		"en": "INSTALLED ×%d (active, no radius stack)",
	},
	&"inter_patch_stack_fmt": {
		"zh": "已安装 ×%d（可叠加）",
		"en": "INSTALLED ×%d (stackable)",
	},
	&"inter_patch_btn": {"zh": "编译安装", "en": "INSTALL"},
	&"inter_port_title_fmt": {
		"zh": "选择下一波生态端口  ·  WAVE %d",
		"en": "SELECT NEXT PORT NODE  ·  WAVE %d",
	},
	&"inter_port_sub": {
		"zh": "步骤 2 / 2  ·  决定下一波通道配比与风险词条（方向键切换 / Enter 确认）",
		"en": "STEP 2 / 2  ·  Set channel mix & risk affix (Arrows / Enter)",
	},
	&"inter_affix_fmt": {"zh": "词条  ·  %s", "en": "AFFIX  ·  %s"},
	&"inter_port_btn_fmt": {"zh": "接入端口  ·  WAVE %d", "en": "ENTER  ·  WAVE %d"},
	&"inter_boss_title": {
		"zh": "终局入侵节点  ·  核心杀毒网关 [BOSS]",
		"en": "FINAL BREACH NODE  ·  CORE AV GATEWAY [BOSS]",
	},
	&"inter_boss_sub": {
		"zh": "步骤 2 / 2  ·  警告：检测到终局防护协议，无波次倒计时",
		"en": "STEP 2 / 2  ·  Warning: final defense protocol, no wave timer",
	},
	&"inter_boss_tag": {"zh": "[ 终局警示  ·  WAVE 6 / 6 ]", "en": "[ FINAL ALERT  ·  WAVE 6 / 6 ]"},
	&"inter_boss_desc": {
		"zh": "三阶段循环：白金弹幕（可劈斩消弹） · 交叉激光（强制走位） · 防火墙收缩。\nBoss 受击剥落碎片并定期召唤三色护卫，拾取可触发过载超频或就地爆破。",
		"en": "3-phase cycle: ring barrage (clearable) · cross lasers (dodge) · shrinking firewall.\nHits shed shards & periodic escorts drop fuel for Overclock or chain blasts.",
	},
	&"inter_boss_btn": {"zh": "突破网关  ·  开始最终决战", "en": "BREACH GATEWAY  ·  FINAL FIGHT"},
	&"inter_sum_shield_fmt": {"zh": "  护盾:%d", "en": "  SHD:%d"},
	&"inter_sum_burst_hint": {"zh": "（下波立即触发超频）", "en": " (OC READY)"},
	&"inter_sum_t2_fmt": {
		"zh": "HP %s%s  |  %s  |  奇点 %d/%d%s\n满阶收益：红→+2临时盾  ·  蓝→减CD0.25s/加速  ·  紫→追踪飞弹",
		"en": "HP %s%s  |  %s  |  OVLD %d/%d%s\nOVERLOAD: RED +2 SHD  ·  BLUE -0.25s CD/HASTE  ·  VIOLET MISSILE",
	},
	&"inter_sum_t01_fmt": {
		"zh": "HP %s%s  |  %s  |  红 %d/%d  ·  蓝 %d/%d  ·  紫 %d/%d",
		"en": "HP %s%s  |  %s  |  R %d/%d  ·  B %d/%d  ·  V %d/%d",
	},
	&"inter_route_t1": {"zh": "一阶去向", "en": "T1 PATH:"},
	&"inter_route_t2": {"zh": "二阶去向", "en": "T2 PATH:"},
	&"inter_route_line_fmt": {
		"zh": "%s  红→%s    蓝→%s    紫→%s",
		"en": "%s  R→%s   B→%s   V→%s",
	},
	&"inter_cur_prefix": {"zh": "\n▶ 当前：", "en": "\n▶ NOW: "},
	&"inter_p06_now_fmt": {"zh": "\n▶ 当前：上限 %d → %d", "en": "\n▶ NOW: MAX HP %d → %d"},
	&"inter_p10_now_fmt": {"zh": "\n▶ 当前：引爆冷却 %.2fs → %.2fs", "en": "\n▶ NOW: CD %.2fs → %.2fs"},
	&"inter_p08_t2_owned": {
		"zh": "已生效（不叠加）：满阶全色碎片拾取半径 +40%（当前 105 px）。",
		"en": "Active (no stack): all shards +40% pickup radius (105 px).",
	},
	&"inter_p08_t2": {
		"zh": "满阶效果：全色碎片拾取半径 +40%（75 → 105 px）。",
		"en": "Tier 2: all shards +40% pickup radius (75 → 105 px).",
	},
	&"inter_p08_t1_owned_fmt": {
		"zh": "已生效（不叠加）：当前%s 150 px，%s 75 px；满阶后全色 105 px。",
		"en": "Active (no stack): %s 150 px, %s 75 px; Tier 2 all 105 px.",
	},
	&"inter_p08_t1_fmt": {
		"zh": "%s拾取 75 → 150 px，%s仍为 75 px；满阶后全色 105 px。",
		"en": "%s 75 → 150 px, %s stays 75 px; Tier 2 all 105 px.",
	},
	&"inter_p08_t0_owned": {
		"zh": "已生效（不叠加）：空白核心当前全色 75 px；首次进化后同色 150 px，满阶后全色 105 px。",
		"en": "Active (no stack): Blank 75 px; T1 match 150 px; T2 all 105 px.",
	},
	&"inter_p08_t0": {
		"zh": "当前（空白核心）全色仍为 75 px；首次进化后同色变为 150 px，满阶后全色 105 px。",
		"en": "Blank stays 75 px; T1 matching color 150 px; T2 all 105 px.",
	},

	# --- P04 Previews ---
	&"p04_evolve_fmt": {"zh": "阈值 %d → %d：立即编译【%s】", "en": "Threshold %d → %d: compiles [%s] now"},
	&"p04_tier_fmt": {"zh": "本阶进化阈值 %d → %d", "en": "Evolution threshold %d → %d"},
	&"p04_burst_fmt": {
		"zh": "奇点阈值 %d → %d：下波立即触发超频（余 %d 点）",
		"en": "Overload %d → %d: triggers OC next wave (%d carry)",
	},
	&"p04_ovld_fmt": {
		"zh": "奇点阈值 %d → %d，还差 %d 点",
		"en": "Overload %d → %d (%d left)",
	},
}

const FORM_NAMES: Dictionary = {
	&"blank": {"zh": "空白核心", "en": "BLANK CORE"},
	&"red_t1": {"zh": "赤红·截断协议", "en": "RED · CLIP PROTOCOL"},
	&"blue_t1": {"zh": "幽蓝·穿透协议", "en": "BLUE · PIERCE PROTOCOL"},
	&"purple_t1": {"zh": "剧紫·注入协议", "en": "VIOLET · INJECT PROTOCOL"},
	&"red_t2": {"zh": "极红·过载环路", "en": "APEX RED · OVERLOAD LOOP"},
	&"blue_t2": {"zh": "极蓝·相干射线", "en": "APEX BLUE · COHERENT BEAM"},
	&"purple_t2": {"zh": "极紫·递归虫群", "en": "APEX VIOLET · RECURSIVE SWARM"},
	&"red_blue_t2": {"zh": "红蓝·回环锯波", "en": "RED+BLUE · SAWTOOTH LOOP"},
	&"red_purple_t2": {"zh": "红紫·雪崩击穿", "en": "RED+VIOLET · AVALANCHE BREAK"},
	&"blue_purple_t2": {"zh": "蓝紫·谐波分频", "en": "BLUE+VIOLET · HARMONIC SPLIT"},
}

const FORM_DESCS: Dictionary = {
	&"blank": {
		"zh": "全自动锁定最近目标，高速预判直线数据包。",
		"en": "Auto-locks nearest hostile and fires predictive linear packets.",
	},
	&"red_t1": {
		"zh": "移速+10%，宽幅赤红扇形斩击并释放猩红剑气，劈斩可消弹，每击杀15敌回1HP。",
		"en": "+10% SPD. Wide slash + wave clears bullets. +1 HP / 15 kills.",
	},
	&"blue_t1": {
		"zh": "移速+20%、攻速+15%，宽判定瞬发青蓝激光，可穿透2名目标。",
		"en": "+20% SPD, +15% ASPD. Wide hitscan beam pierces 2 foes.",
	},
	&"purple_t1": {
		"zh": "暴击+10%，高速紫弹挂载病毒码，1.5s后或目标死亡引发紫色AOE爆炸。",
		"en": "+10% CRIT. Viral shots detonate in AOE after 1.5s or on kill.",
	},
	&"red_t2": {
		"zh": "血量+40、范围+50%，360°环形重斩（可消弹）+贴身反伤，每击杀15敌回1HP。",
		"en": "+40 HP, +50% ARC. 360° heavy cleave clears bullets + thorns.",
	},
	&"blue_t2": {
		"zh": "移速+30%、暴击+25%，无限穿透高频狙击激光，移动留下示波残影。",
		"en": "+30% SPD, +25% CRIT. Infinite-pierce sniper beam + trace echoes.",
	},
	&"purple_t2": {
		"zh": "爆炸范围+35%，病毒爆炸自动传染并孵化友方紫色追踪自爆虫。",
		"en": "+35% BLAST. Viral pops spread & spawn homing seeker worms.",
	},
	&"red_blue_t2": {
		"zh": "移速+15%，高速穿透回旋光刃，飞回核心刮起吸血刀阵并可消弹。",
		"en": "+15% SPD. Returning sawblade clears bullets & siphons HP.",
	},
	&"red_purple_t2": {
		"zh": "击退+100%、伤害+30%，重锤轰飞敌人碰撞触发连环大爆炸并可消弹。",
		"en": "+100% KB, +30% DMG. Heavy slam turns foes into chain bombs.",
	},
	&"blue_purple_t2": {
		"zh": "射速+20%，穿透激光每击穿1名敌人即折射分裂3道追踪副射线。",
		"en": "+20% ROF. Each pierced foe splits 3 homing prism rays.",
	},
}

const PATCH_DATA: Dictionary = {
	&"P01": {
		"name_zh": "高能爆破协议", "name_en": "HIGH-GAIN BLAST",
		"tag_zh": "爆破流", "tag_en": "BLAST",
		"desc_zh": "碎片引爆基础伤害 +40%，爆炸半径 +20%",
		"desc_en": "Shard blast DMG +40%, blast radius +20%.",
	},
	&"P02": {
		"name_zh": "连锁共振器", "name_en": "CHAIN RESONATOR",
		"tag_zh": "爆破清屏", "tag_en": "CHAIN",
		"desc_zh": "同色连锁传导半径 +35%，每次连锁伤害递增 +8%",
		"desc_en": "Chain link radius +35%, +8% DMG per jump.",
	},
	&"P03": {
		"name_zh": "碎片回收脚本", "name_en": "SALVAGE SCRIPT",
		"tag_zh": "爆破续航", "tag_en": "SUSTAIN",
		"desc_zh": "单次连锁引爆 ≥4 颗碎片时恢复 3 HP",
		"desc_en": "Chains of ≥4 shards restore 3 HP.",
	},
	&"P04": {
		"name_zh": "快速编译指令", "name_en": "FAST COMPILE",
		"tag_zh": "速变成型", "tag_en": "TEMPO",
		"desc_zh": "形态进化所需能量阈值降低 20%",
		"desc_en": "Evolution energy threshold -20%.",
	},
	&"P05": {
		"name_zh": "超频驱动器", "name_en": "OVERCLOCK DRIVE",
		"tag_zh": "泛用机动", "tag_en": "MOBILITY",
		"desc_zh": "移动速度 +15%，主武器攻击速度 +15%",
		"desc_en": "Move speed +15%, attack speed +15%.",
	},
	&"P06": {
		"name_zh": "内存扩容芯片", "name_en": "MEMORY EXPAND",
		"tag_zh": "生存容错", "tag_en": "VITALS",
		"desc_zh": "最大生命值 +25，并立即恢复等量生命",
		"desc_en": "Max HP +25 and heal 25 HP now.",
	},
	&"P07": {
		"name_zh": "缓存延长器", "name_en": "BUFFER EXTENDER",
		"tag_zh": "控球囤爆", "tag_en": "CACHE",
		"desc_zh": "地面数据碎片存活时间 +10 秒",
		"desc_en": "Dropped shard lifetime +10s.",
	},
	&"P08": {
		"name_zh": "精准磁力过滤", "name_en": "MAGNETIC FILTER",
		"tag_zh": "纯色提纯", "tag_en": "FILTER",
		"desc_zh": "进化后同色碎片拾取半径翻倍（150px）；满阶后全色 +40%（105px）",
		"desc_en": "T1 match pickup 2× (150px); T2 all +40% (105px).",
	},
	&"P09": {
		"name_zh": "不稳定代码", "name_en": "VOLATILE CODE",
		"tag_zh": "资源爆发", "tag_en": "DROPS",
		"desc_zh": "主武器击杀敌人有 15% 概率额外掉 1 颗随机色碎片",
		"desc_en": "15% chance on weapon kill to drop +1 random shard.",
	},
	&"P10": {
		"name_zh": "热插拔冷却", "name_en": "HOT-SWAP COOLER",
		"tag_zh": "高频爆破", "tag_en": "COOLDOWN",
		"desc_zh": "引爆技能冷却时间减少 35%（基于当前基础值）",
		"desc_en": "Detonate cooldown -35% (multiplicative).",
	},
}

const PORT_NAMES: Dictionary = {
	&"red_sector": {"zh": "赤红截断扇区", "en": "RED CLIP SECTOR"},
	&"red_trunk": {"zh": "赤红纯度主干", "en": "PURE RED TRUNK"},
	&"blue_matrix": {"zh": "幽蓝探针矩阵", "en": "BLUE PROBE MATRIX"},
	&"blue_channel": {"zh": "幽蓝相干信道", "en": "COHERENT BLUE BUS"},
	&"purple_hive": {"zh": "剧紫注入巢区", "en": "VIOLET INJECT HIVE"},
	&"red_purple": {"zh": "红紫击穿回廊", "en": "R/V BREAK CORRIDOR"},
	&"blue_purple": {"zh": "蓝紫分频缓存", "en": "B/V SPLIT CACHE"},
	&"balanced": {"zh": "均衡混合端口", "en": "BALANCED MIX PORT"},
	&"boss_gateway": {"zh": "核心杀毒网关 · [BOSS]", "en": "CORE AV GATEWAY · [BOSS]"},
}

const PORT_DANGER: Dictionary = {
	"安全": {"zh": "安全", "en": "SAFE"},
	"警告": {"zh": "警告", "en": "WARN"},
	"高危": {"zh": "高危", "en": "HIGH"},
	"终局": {"zh": "终局", "en": "FINAL"},
}

const AFFIX_DATA: Dictionary = {
	&"data_overflow": {
		"name_zh": "数据溢出", "name_en": "DATA OVERFLOW",
		"desc_zh": "碎片掉落量 +50%", "desc_en": "Shard drop rate +50%.",
	},
	&"system_repair": {
		"name_zh": "系统修复", "name_en": "SYSTEM REPAIR",
		"desc_zh": "进场立即恢复 30% 最大生命", "desc_en": "Heal 30% max HP on entry.",
	},
	&"high_bounty": {
		"name_zh": "高危悬赏", "name_en": "HIGH BOUNTY",
		"desc_zh": "必刷 2 精英，下波补丁 4 选 1", "desc_en": "+2 elites; next patch offers 4.",
	},
	&"boss_gateway": {
		"name_zh": "核心杀毒网关", "name_en": "CORE AV GATEWAY",
		"desc_zh": "无倒计时决战 · 三阶段技能循环 · 定期召唤三色护卫提供碎片补给",
		"desc_en": "No timer · 3 phases · periodic tri-color escorts.",
	},
	&"none": {
		"name_zh": "常规协议", "name_en": "NOMINAL",
		"desc_zh": "三色均衡刷新", "desc_en": "Standard traffic, no extra risk.",
	},
}

const BOSS_PHASES: Dictionary = {
	1: {"zh": "P1 · 白金弹幕", "en": "P1 · RING BARRAGE"},
	2: {"zh": "P2 · 交叉激光/冲锋", "en": "P2 · LASER / CHARGE"},
	3: {"zh": "P3 · 防火墙收缩", "en": "P3 · FIREWALL SHRINK"},
}


func is_en() -> bool:
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null:
		return String(sm.get("language")) == "en"
	return false


func t(key: StringName) -> String:
	var entry: Variant = STRINGS.get(key, null)
	if entry is Dictionary:
		var d: Dictionary = entry
		return String(d.get("en" if is_en() else "zh", d.get("zh", String(key))))
	return String(key)


func tf(key: StringName, args: Array) -> String:
	return t(key) % args


func form_name(form: EvolutionFormData) -> String:
	if form == null:
		return form_name_by_id(&"blank")
	var entry: Variant = FORM_NAMES.get(form.form_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("en" if is_en() else "zh", form.display_name))
	return form.display_name


func form_name_by_id(form_id: StringName) -> String:
	var entry: Variant = FORM_NAMES.get(form_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("en" if is_en() else "zh", String(form_id)))
	return String(form_id)


func form_desc(form_id: StringName) -> String:
	var entry: Variant = FORM_DESCS.get(form_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("en" if is_en() else "zh", ""))
	return "Pure 2D vector virus core." if is_en() else "纯 2D 赛博病毒核心。"


func patch_name(patch_id: StringName, fallback: String = "") -> String:
	var entry: Variant = PATCH_DATA.get(patch_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("name_en" if is_en() else "name_zh", fallback))
	return fallback


func patch_tag(patch_id: StringName, fallback: String = "") -> String:
	var entry: Variant = PATCH_DATA.get(patch_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("tag_en" if is_en() else "tag_zh", fallback))
	return fallback


func patch_desc(patch_id: StringName, fallback: String = "") -> String:
	var entry: Variant = PATCH_DATA.get(patch_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("desc_en" if is_en() else "desc_zh", fallback))
	return fallback


func port_name(port: PortNodeData) -> String:
	if port == null:
		return ""
	if not is_en():
		return port.port_name
	var entry: Variant = PORT_NAMES.get(port.port_id, null)
	if entry is Dictionary:
		var base: String = String((entry as Dictionary).get("en", port.port_name))
		if port.port_id == &"boss_gateway":
			return base
		return "%s · W%d" % [base, port.target_wave]
	return port.port_name


func port_danger(danger_level: String) -> String:
	var entry: Variant = PORT_DANGER.get(danger_level, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("en" if is_en() else "zh", danger_level))
	return danger_level


func port_affix_name(affix_id: StringName, fallback: String = "") -> String:
	if not is_en() and not fallback.is_empty():
		return fallback
	var entry: Variant = AFFIX_DATA.get(affix_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("name_en" if is_en() else "name_zh", fallback))
	return fallback


func port_affix_desc(affix_id: StringName, fallback: String = "") -> String:
	if not is_en() and not fallback.is_empty():
		return fallback
	var entry: Variant = AFFIX_DATA.get(affix_id, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("desc_en" if is_en() else "desc_zh", fallback))
	return fallback


func boss_name(raw_name: String = "") -> String:
	if is_en():
		return "CORE AV GATEWAY"
	return raw_name if not raw_name.is_empty() else "核心杀毒网关"


func boss_phase(phase: int) -> String:
	var key: int = clampi(phase, 1, 3)
	var entry: Variant = BOSS_PHASES.get(key, null)
	if entry is Dictionary:
		return String((entry as Dictionary).get("en" if is_en() else "zh", ""))
	return "P%d" % phase
