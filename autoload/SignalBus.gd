extends Node

## 核心架构全局信号
signal fragment_absorbed(color_type: int, value: int)
signal fragment_chain_exploded(chain_count: int, world_pos: Vector2)
signal form_evolved(new_form: Resource)
signal wave_cleared(wave_index: int)

## 战斗与 UI 通信信号
signal player_hp_changed(current_hp: float, max_hp: float)
signal player_shield_changed(current_shield: float, max_shield: float, aegis_ready: bool)
signal player_died()
signal energy_changed(red_energy: int, blue_energy: int, purple_energy: int, threshold: int)
signal overflow_absorbed(color_type: int, value: int)
signal overload_progress_changed(progress: int, threshold: int, overclock_remaining: float)
signal singularity_overload_triggered(overclock_duration: float)
signal detonate_cooldown_changed(remaining: float, duration: float)
signal detonate_failed_no_target()
signal enemy_killed(enemy: Node2D, color_type: int, killer_source: StringName)
signal camera_shake_requested(intensity: float)
signal hitstop_requested(duration: float, time_scale: float)

## M2 补丁、波次与选门信号
signal patch_acquired(patch: Resource)
signal wave_started(wave_index: int, duration: float, port_name: String)
signal wave_time_updated(wave_index: int, remaining_time: float, max_enemies: int)
signal formation_queued(wave_index: int, kind: StringName, at: float)
signal intermission_started(wave_cleared_index: int)
signal intermission_completed(selected_port: Resource)
signal m2_victory()

## M3 Boss 战与完整流程信号
signal boss_spawned(boss_name: String, max_hp: float)
signal boss_hp_changed(current_hp: float, max_hp: float, phase: int)
signal boss_phase_changed(phase: int)
signal boss_firewall_changed(inset_ratio: float)
signal boss_defeated()
signal game_victory()

## 战斗观测信号（供验证与数据统计，无副作用）
signal damage_dealt(target: Node2D, amount: float, source: StringName)
signal virus_infected(target: Node2D, source: Node2D, from_spread: bool)
signal virus_exploded(origin_target: Node2D, world_pos: Vector2, damage: float)
