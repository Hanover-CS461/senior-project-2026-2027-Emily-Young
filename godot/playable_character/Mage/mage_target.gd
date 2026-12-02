extends Node3D

@export var minimum_distance: float = 0.0
@export var maximum_distance: float = 10.0
@export var projectile_scene: PackedScene
@export var spawn_forward_offset: float = 1.2
@export var spawn_height_offset: float = 0.8

@export var keyboard_aim_distance_speed: float = 3.0

var arduino: Variant = null

var is_charging: bool = false
var has_initialized_slider: bool = false

var keyboard_was_aiming: bool = false
var keyboard_aim_distance: float = 0.0
var _charge_loop: AudioStreamPlayer

@onready var circle: Node3D = $Circle
@onready var aim_line: Node3D = $AimLine


func _ready() -> void:
	arduino = ArduinoMage
	visible = false
	keyboard_aim_distance = minimum_distance

	if circle == null:
		push_error("Mage aiming: Circle node not found.")

	if aim_line == null:
		push_error("Mage aiming: AimLine node not found.")

	_charge_loop = AudioManager.create_loop_2d(
		"mage/mage_cast_charge_loop.ogg", self, "CastChargeLoop"
	)

	if _charge_loop != null:
		_charge_loop.volume_db = -10.0


func _get_mage() -> Node:
	return get_parent()


func _mage_is_dead() -> bool:
	var mage := _get_mage()

	if not is_instance_valid(mage):
		return true

	return bool(mage.get("is_dead"))


func _cancel_spellcasting() -> void:
	keyboard_was_aiming = false
	is_charging = false
	visible = false

	if is_instance_valid(_charge_loop):
		_charge_loop.stop()

	var mage := _get_mage()

	if is_instance_valid(mage):
		if mage.has_method("finish_spellcasting"):
			mage.call("finish_spellcasting")

	# Reset the controller slider state so a held slider
	# cannot immediately resume casting after revival.
	has_initialized_slider = false


func _start_spellcasting() -> void:
	if _mage_is_dead():
		return

	if is_instance_valid(_charge_loop) and not _charge_loop.playing:
		_charge_loop.play()

	var mage := _get_mage()

	if is_instance_valid(mage) and mage.has_method("play_spellcasting_animation"):
		mage.call("play_spellcasting_animation")


func _finish_spellcasting() -> void:
	if is_instance_valid(_charge_loop):
		_charge_loop.stop()

	var mage := _get_mage()

	if is_instance_valid(mage) and mage.has_method("finish_spellcasting"):
		mage.call("finish_spellcasting")


func _process(delta: float) -> void:
	# DEAD PLAYERS CANNOT AIM OR CAST.
	if _mage_is_dead():
		if keyboard_was_aiming or is_charging or visible:
			_cancel_spellcasting()
		return

	if not is_instance_valid(arduino):
		return

	# ----------------------------------------
	# KEYBOARD AIMING
	# Hold Control to extend the aim.
	# Release Control to cast.
	# ----------------------------------------

	var keyboard_aiming: bool = Input.is_action_pressed("mage_cast_spell")

	if keyboard_aiming:
		if not keyboard_was_aiming:
			keyboard_aim_distance = minimum_distance
			is_charging = false
			_start_spellcasting()

		keyboard_was_aiming = true
		visible = true

		keyboard_aim_distance += keyboard_aim_distance_speed * delta
		keyboard_aim_distance = clampf(keyboard_aim_distance, minimum_distance, maximum_distance)

		_update_aim_visuals(keyboard_aim_distance)
		return

	elif keyboard_was_aiming:
		keyboard_was_aiming = false
		visible = false

		if not _mage_is_dead():
			cast_spell()

		return

	# ----------------------------------------
	# ARDUINO SLIDER AIMING
	# ----------------------------------------

	if not arduino.has_received_slider:
		return

	if not has_initialized_slider:
		has_initialized_slider = true
		is_charging = false
		visible = false
		return

	var slider_value: float = float(arduino.slider)

	if slider_value < 0.95:
		if not is_charging:
			_start_spellcasting()

		is_charging = true
		visible = true

		var amount: float = clampf((0.95 - slider_value) / 0.95, 0.0, 1.0)

		var distance: float = lerpf(minimum_distance, maximum_distance, amount)

		_update_aim_visuals(distance)

	else:
		if is_charging:
			if not _mage_is_dead():
				cast_spell()

			is_charging = false

		visible = false


func _update_aim_visuals(distance: float) -> void:
	if not is_instance_valid(circle):
		return

	if not is_instance_valid(aim_line):
		return

	position = Vector3(0.0, 0.0, distance)

	var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.005) * 0.08

	circle.scale = Vector3(pulse, 1.0, pulse)

	aim_line.position = Vector3.ZERO
	aim_line.scale = Vector3(1.0, distance, 1.0)


func cast_spell() -> void:
	# FINAL SAFETY CHECK: NEVER CAST WHILE DEAD.
	if _mage_is_dead():
		_cancel_spellcasting()
		return

	if projectile_scene == null:
		push_error("Mage aiming: Projectile scene is not assigned.")
		_finish_spellcasting()
		return

	if not is_instance_valid(arduino):
		push_error("Mage aiming: ArduinoMage is unavailable.")
		_finish_spellcasting()
		return

	var mage: Node3D = get_parent() as Node3D

	if not is_instance_valid(mage):
		push_error("Mage aiming: Parent Mage node not found.")
		_finish_spellcasting()
		return

	if not is_instance_valid(circle):
		push_error("Mage aiming: Circle node is unavailable.")
		_finish_spellcasting()
		return

	var spells_value: Variant = arduino.get("spells")
	var selected_value: Variant = arduino.get("selected_spell")

	if not spells_value is Array:
		push_error("Mage aiming: ArduinoMage.spells is not an Array.")
		_finish_spellcasting()
		return

	var spells: Array = spells_value
	var selected_spell: int = int(selected_value)

	if selected_spell < 0 or selected_spell >= spells.size():
		push_error("Mage aiming: Selected spell index is invalid.")
		_finish_spellcasting()
		return

	var spell_name: String = str(spells[selected_spell])

	if mage.has_method("can_afford_spell") and not bool(mage.call("can_afford_spell", spell_name)):
		print("Mage does not have enough mana for ", spell_name, ".")
		AudioManager.play_sfx("mage/mage_spell_switch.wav", 0.04, -12.0)
		_finish_spellcasting()
		return

	var target_position: Vector3 = circle.global_position + global_transform.basis.z * 0.5

	var projectile: Node = projectile_scene.instantiate()

	var multiplier: float = 1.0

	if "spell_damage_multiplier" in mage:
		multiplier = float(mage.get("spell_damage_multiplier"))

	if projectile.has_method("set_damage_multiplier"):
		projectile.call("set_damage_multiplier", multiplier)

	var active_scene: Node = get_tree().current_scene

	if active_scene == null:
		push_error("Mage aiming: Current scene is unavailable.")
		projectile.free()
		_finish_spellcasting()
		return

	if (
		mage.has_method("spend_mana_for_spell")
		and not bool(mage.call("spend_mana_for_spell", spell_name))
	):
		projectile.free()
		_finish_spellcasting()
		return

	active_scene.add_child(projectile)

	if not projectile is Node3D:
		push_error("Mage aiming: Projectile must be a Node3D.")
		projectile.queue_free()
		_finish_spellcasting()
		return

	var projectile_3d: Node3D = projectile as Node3D

	var spawn_position: Vector3 = mage.global_position
	spawn_position += -mage.global_basis.z * spawn_forward_offset
	spawn_position.y += spawn_height_offset

	projectile_3d.global_position = spawn_position

	projectile.call("set_target", target_position)

	projectile.call("set_spell", spell_name)

	match spell_name:
		"Fireball":
			AudioManager.play_sfx("mage/mage_fireball_cast.wav", 0.0, -5.0)
		"Ice":
			AudioManager.play_sfx("mage/mage_ice_cast.wav", 0.0, -5.0)
		"Heal":
			AudioManager.play_sfx("mage/mage_heal_cast.wav", 0.0, -5.0)

	AudioManager.play_sfx("mage/mage_spell_release.wav", 0.0, -8.0)

	print(
		"Mage cast: ",
		spell_name,
		" | Damage multiplier: ",
		multiplier,
		" | Target: ",
		target_position
	)

	_finish_spellcasting()
