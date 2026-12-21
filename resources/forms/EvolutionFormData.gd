class_name EvolutionFormData
extends Resource

@export var form_id: StringName = &"blank"
@export var display_name: String = "空白核心"
@export var tier: int = 0
@export var color_type: int = 0
@export var secondary_color_type: int = 0
@export var weapon_scene: PackedScene
@export var move_speed_multiplier: float = 1.0
@export var attack_speed_multiplier: float = 1.0
@export var max_hp_bonus: float = 0.0
@export var range_multiplier: float = 1.0
@export var crit_chance_bonus: float = 0.0
@export var explosion_radius_bonus: float = 0.0
@export var knockback_multiplier: float = 1.0
@export var damage_multiplier: float = 1.0
@export var has_thorns_and_aegis: bool = false
@export var leaves_afterimage: bool = false
@export var lifesteal_enhanced: bool = false
@export var core_color: Color = Color("#F0F6FF")
@export var accent_color: Color = Color("#F0F6FF")
@export var core_polygon: PackedVector2Array = PackedVector2Array()
@export var outer_polygon: PackedVector2Array = PackedVector2Array()
@export var visual_style: StringName = &"blank"
