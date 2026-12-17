extends Node

@export_range(1, 12) var kills_per_level := 3
@export_range(10, 100) var skill_cost := 50
@export_range(0.5, 10.0) var recovery_per_second := 3.0
@export_range(0.5, 5.0) var energy_per_hit := 1.0
@onready var enemies := get_node("../Drones")
var charge := 0.0
var level: int:
	get: return mini(3, 1 + floori(float(enemies.defeated) / kills_per_level))

func advance(dt: float) -> void:
	charge = minf(charge + recovery_per_second * dt, skill_cost * 2.0)

func reward_gun_hit() -> void:
	charge = minf(charge + energy_per_hit, skill_cost * 2.0)

func spend_skill() -> bool:
	if charge < skill_cost: return false
	charge -= skill_cost
	return true
