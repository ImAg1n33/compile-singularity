extends SceneTree

# 核心数值基线门禁：锁定当前版本的 Boss / 敌人 / 进化与过载阈值。
# 数值调整必须同步更新这里，防止意外改动。

var _failures: Array[String] = []
var _checks: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== BALANCE BASELINE LOCK VERIFICATION START ===")

	# 1. Boss max_hp / initial hp
	var boss_scene: PackedScene = load("res://scenes/enemies/Boss.tscn") as PackedScene
	_assert(boss_scene != null, "Boss.tscn loads")
	if boss_scene != null:
		var boss: Node = boss_scene.instantiate()
		_assert(is_equal_approx(float(boss.get("max_hp")), 3200.0), "Boss max_hp == 3200.0 (got %.1f)" % float(boss.get("max_hp")))
		_assert(is_equal_approx(float(boss.get("hp")), 3200.0), "Boss default hp == 3200.0 (got %.1f)" % float(boss.get("hp")))
		boss.free()

	# 2. Three regular enemy EnemyData resources (HP / move_speed / damage)
	var brute: Resource = load("res://resources/enemies/enemy_brute.tres")
	_assert(brute != null, "enemy_brute.tres loads")
	if brute != null:
		_assert(brute.get("enemy_id") == &"brute", "Brute enemy_id == brute")
		_assert(is_equal_approx(float(brute.get("max_hp")), 35.0), "Brute max_hp == 35.0 (got %.1f)" % float(brute.get("max_hp")))
		_assert(is_equal_approx(float(brute.get("move_speed")), 135.0), "Brute move_speed == 135.0 (got %.1f)" % float(brute.get("move_speed")))
		_assert(is_equal_approx(float(brute.get("contact_damage")), 12.0), "Brute contact_damage == 12.0 (got %.1f)" % float(brute.get("contact_damage")))

	var tracer: Resource = load("res://resources/enemies/enemy_tracer.tres")
	_assert(tracer != null, "enemy_tracer.tres loads")
	if tracer != null:
		_assert(tracer.get("enemy_id") == &"tracer", "Tracer enemy_id == tracer")
		_assert(is_equal_approx(float(tracer.get("max_hp")), 18.0), "Tracer max_hp == 18.0 (got %.1f)" % float(tracer.get("max_hp")))
		_assert(is_equal_approx(float(tracer.get("move_speed")), 175.0), "Tracer move_speed == 175.0 (got %.1f)" % float(tracer.get("move_speed")))
		_assert(is_equal_approx(float(tracer.get("projectile_damage")), 10.0), "Tracer projectile_damage == 10.0 (got %.1f)" % float(tracer.get("projectile_damage")))

	var worm: Resource = load("res://resources/enemies/enemy_worm.tres")
	_assert(worm != null, "enemy_worm.tres loads")
	if worm != null:
		_assert(worm.get("enemy_id") == &"worm", "Worm enemy_id == worm")
		_assert(is_equal_approx(float(worm.get("max_hp")), 22.0), "Worm max_hp == 22.0 (got %.1f)" % float(worm.get("max_hp")))
		_assert(is_equal_approx(float(worm.get("move_speed")), 270.0), "Worm move_speed == 270.0 (got %.1f)" % float(worm.get("move_speed")))
		_assert(is_equal_approx(float(worm.get("contact_damage")), 15.0), "Worm contact_damage == 15.0 (got %.1f)" % float(worm.get("contact_damage")))

	# 3. GameState evolution & overload thresholds (constants + runtime getters without P04)
	var gs: Node = root.get_node("GameState")
	_assert(gs != null, "GameState autoload exists")
	if gs != null:
		gs.call(&"reset_run")
		_assert(int(gs.get("TIER1_THRESHOLD")) == 15, "TIER1_THRESHOLD == 15 (got %d)" % int(gs.get("TIER1_THRESHOLD")))
		_assert(int(gs.get("TIER2_THRESHOLD")) == 30, "TIER2_THRESHOLD == 30 (got %d)" % int(gs.get("TIER2_THRESHOLD")))
		_assert(int(gs.get("OVERLOAD_SINGULARITY_THRESHOLD")) == 35, "OVERLOAD_SINGULARITY_THRESHOLD == 35 (got %d)" % int(gs.get("OVERLOAD_SINGULARITY_THRESHOLD")))

		gs.set("current_tier", 0)
		_assert(int(gs.call(&"get_current_threshold")) == 15, "Runtime Tier 0 threshold == 15 (got %d)" % int(gs.call(&"get_current_threshold")))
		gs.set("current_tier", 1)
		_assert(int(gs.call(&"get_current_threshold")) == 30, "Runtime Tier 1 threshold == 30 (got %d)" % int(gs.call(&"get_current_threshold")))
		_assert(int(gs.call(&"get_overload_threshold")) == 35, "Runtime overload threshold (no P04) == 35 (got %d)" % int(gs.call(&"get_overload_threshold")))
		gs.call(&"reset_run")

	print("=== BALANCE BASELINE SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)
