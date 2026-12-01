extends Node3D

var health: float = 100.0
var max_health: float = 100.0
var is_dead: bool = false
var damage_taken: float = 0.0


func take_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	damage_taken += amount
	health = maxf(0.0, health - amount)

	if health <= 0.0:
		is_dead = true


func take_dot_damage(amount: float) -> void:
	take_damage(amount)
