extends CharacterBody3D
## Mage player controller: movement, camera, spell selection, health, death, and revive.

const WALK_SPEED: float = 2.0
const RUN_SPEED: float = 4.0
const JUMP_VELOCITY: float = 4.5

const SPELLCAST_ANIMATION: String = "Rig_Medium_CombatRanged/Ranged_Magic_Spellcasting"

@export var mouse_sensitivity: float = 0.002
@export var joystick_camera_sensitivity: float = 2.0
@export var camera_dead_zone: float = 0.08
@export var look_up_down_limit: float = 0.4

@onready var camera_pivot: Node3D = $CameraPivot
@onready var animation_player: AnimationPlayer = $Mage/AnimationPlayer

var current_animation: String = ""
var is_jumping: bool = false
var is_landing: bool = false
var is_hit: bool = false
var is_dead: bool = false
var is_casting_spell: bool = false

const SPELL_MANA_COSTS := {
	"Fireball": 30.0,
	"Ice": 20.0,
	"Heal": 40.0,
}

# HEALTH
var max_health: int = 100
var health: int = 100

# MANA
@export var max_mana: float = 100.0
@export var mana_regen: float = 8.0
var mana: float = 100.0

# POWER UPGRADE
# 1.0 = normal damage
# 1.25 = 25% increased spell damage
var spell_damage_multiplier: float = 1.0
var _footstep_timer: float = 0.0

var arduino: Variant = null

# Read by the aiming script to trigger the existing projectile system.
var keyboard_cast_requested: bool = false


func _ready() -> void:
	add_to_group("players")
	add_to_group("player1")

	arduino = ArduinoMage
	mana = max_mana

	# The animation loops only while the Mage is charging.
	if animation_player.has_animation(SPELLCAST_ANIMATION):
		var spell_animation: Animation = animation_player.get_animation(SPELLCAST_ANIMATION)
		spell_animation.loop_mode = Animation.LOOP_LINEAR
	else:
		push_warning("Mage spellcasting animation not found: " + SPELLCAST_ANIMATION)

	play_animation("Rig_Medium_General/Idle_A")

	update_health_bar()


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return

	if event.is_action_pressed("mage_spell_previous"):
		_cycle_spell(-1)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("mage_spell_next"):
		_cycle_spell(1)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("mage_cast_spell"):
		keyboard_cast_requested = true
		play_spellcasting_animation()
		get_viewport().set_input_as_handled()


func _cycle_spell(direction: int) -> void:
	if is_dead:
		return

	if not is_instance_valid(arduino):
		return

	var spells_value: Variant = arduino.get("spells")

	if not spells_value is Array:
		push_warning("ArduinoMage has no valid spells array.")
		return

	var spells: Array = spells_value

	if spells.is_empty():
		return

	var selected_spell: int = int(arduino.get("selected_spell"))

	selected_spell = posmod(selected_spell + direction, spells.size())

	arduino.set("selected_spell", selected_spell)
	AudioManager.play_sfx("mage/mage_spell_switch.wav", 0.04, -8.0)

	print("Mage selected spell: ", spells[selected_spell])


func play_animation(animation_name: String) -> void:
	if current_animation != animation_name:
		animation_player.play(animation_name)
		current_animation = animation_name


func play_spellcasting_animation() -> void:
	if is_dead or is_hit or is_jumping or is_landing:
		return

	if not animation_player.has_animation(SPELLCAST_ANIMATION):
		push_warning("Mage spellcasting animation is unavailable.")
		return

	is_casting_spell = true
	play_animation(SPELLCAST_ANIMATION)


# Called by MageAiming immediately after the projectile launches.
func finish_spellcasting() -> void:
	is_casting_spell = false


# POWER UPGRADE
func apply_power_upgrade(multiplier: float) -> bool:
	if is_dead:
		return false

	spell_damage_multiplier *= maxf(multiplier, 1.0)

	print("Mage spell damage multiplier: ", spell_damage_multiplier)

	return true


func get_spell_damage_multiplier() -> float:
	return spell_damage_multiplier


func get_spell_cost(spell: String) -> float:
	return float(SPELL_MANA_COSTS.get(spell, 0.0))


func can_afford_spell(spell: String) -> bool:
	return mana >= get_spell_cost(spell)


func spend_mana_for_spell(spell: String) -> bool:
	var cost: float = get_spell_cost(spell)

	if mana < cost:
		return false

	mana = maxf(0.0, mana - cost)
	return true


# AIMING SYSTEM
func _cancel_aiming() -> void:
	var aiming_node: Node = find_child("MageAiming", true, false)

	if aiming_node == null:
		# Also support an aiming node with a different name
		# if it is a direct child of Player1.
		for child in get_children():
			if child.has_method("_cancel_spellcasting"):
				aiming_node = child
				break

	if aiming_node != null:
		if aiming_node.has_method("_cancel_spellcasting"):
			aiming_node.call("_cancel_spellcasting")

	is_casting_spell = false
	keyboard_cast_requested = false


func _input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return

	# Mouse camera control.
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			rotate_y(-event.relative.x * mouse_sensitivity)

			camera_pivot.rotate_x(event.relative.y * mouse_sensitivity)

			camera_pivot.rotation.x = clampf(
				camera_pivot.rotation.x, -look_up_down_limit, look_up_down_limit
			)

	# Capture the mouse when clicking in the game.
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return

	_update_gravity(delta)

	if is_dead:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	mana = minf(max_mana, mana + mana_regen * delta)
	_update_hit_state()
	_update_arduino_camera(delta)

	var direction: Vector3 = _get_movement_direction()

	_update_jump()

	var should_run: bool = _should_run()

	_update_movement(direction, should_run)
	move_and_slide()
	_update_footsteps(delta, direction, should_run)
	_update_landing(direction, should_run)


func _update_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta


func _update_hit_state() -> void:
	if (
		is_hit
		and animation_player.current_animation_position >= animation_player.current_animation_length
	):
		is_hit = false


func _update_arduino_camera(delta: float) -> void:
	if not is_instance_valid(arduino):
		return

	var camera_x: float = float(arduino.camera_x)
	var camera_y: float = float(arduino.camera_y)

	if absf(camera_x) < camera_dead_zone:
		camera_x = 0.0

	if absf(camera_y) < camera_dead_zone:
		camera_y = 0.0

	rotate_y(-camera_x * joystick_camera_sensitivity * delta)
	camera_pivot.rotate_x(camera_y * joystick_camera_sensitivity * delta)
	camera_pivot.rotation.x = clampf(
		camera_pivot.rotation.x, -look_up_down_limit, look_up_down_limit
	)


func _get_local_movement_input() -> Vector3:
	var direction := Vector3.ZERO

	if is_instance_valid(arduino):
		direction.x = -float(arduino.joystick_x)
		direction.z = -float(arduino.joystick_y)

	if Input.is_action_pressed("move_forward"):
		direction.z += 1.0

	if Input.is_action_pressed("move_backward"):
		direction.z -= 1.0

	if Input.is_action_pressed("move_left"):
		direction.x += 1.0

	if Input.is_action_pressed("move_right"):
		direction.x -= 1.0

	return direction


func _get_movement_direction() -> Vector3:
	var direction: Vector3 = _get_local_movement_input()

	if direction.length() > 1.0:
		direction = direction.normalized()

	if direction.length() > 0.0:
		direction = transform.basis * direction
		direction.y = 0.0
		direction = direction.normalized()

	return direction


func _update_jump() -> void:
	var jump_requested: bool = Input.is_action_just_pressed("jump")

	if is_instance_valid(arduino) and arduino.jump_pressed:
		jump_requested = true
		arduino.jump_pressed = false

	if jump_requested and is_on_floor() and not is_landing and not is_hit:
		is_casting_spell = false
		velocity.y = JUMP_VELOCITY
		is_jumping = true
		AudioManager.play_sfx_3d("mage/mage_jump.wav", global_position, 0.05, -8.0)
		play_animation("Rig_Medium_MovementBasic/Jump_Start")


func _should_run() -> bool:
	var should_run: bool = Input.is_action_pressed("run")

	if is_instance_valid(arduino) and arduino.sprint_pressed:
		should_run = true

	return should_run


func _update_movement(direction: Vector3, should_run: bool) -> void:
	var local_direction: Vector3 = _get_local_movement_input()

	if direction.length() > 0.0:
		is_casting_spell = false

		if should_run:
			velocity.x = direction.x * RUN_SPEED
			velocity.z = direction.z * RUN_SPEED

			if not is_jumping and not is_landing and not is_hit:
				play_animation("Rig_Medium_MovementBasic/Running_A")
		else:
			velocity.x = direction.x * WALK_SPEED
			velocity.z = direction.z * WALK_SPEED

			if not is_jumping and not is_landing and not is_hit:
				if local_direction.z > 0.15:
					play_animation("Rig_Medium_MovementBasic/Walking_C")
				elif local_direction.z < -0.15:
					play_animation("Rig_Medium_MovementAdvanced/Walking_Backwards")
				else:
					play_animation("Rig_Medium_MovementBasic/Walking_C")
	else:
		velocity.x = 0.0
		velocity.z = 0.0

		if not is_jumping and not is_landing and not is_hit:
			if not is_casting_spell:
				play_animation("Rig_Medium_General/Idle_A")


func _update_footsteps(delta: float, direction: Vector3, should_run: bool) -> void:
	if direction.length() <= 0.0 or not is_on_floor() or is_dead:
		return

	_footstep_timer -= delta

	if _footstep_timer > 0.0:
		return

	_footstep_timer = 0.28 if should_run else 0.42

	var steps: Array[String] = [
		"mage/mage_footstep_1.wav",
		"mage/mage_footstep_2.wav",
		"mage/mage_footstep_3.wav",
	]

	AudioManager.play_sfx_3d(steps.pick_random(), global_position, 0.08, -14.0)


func _update_landing(direction: Vector3, should_run: bool) -> void:
	if is_jumping and is_on_floor():
		is_jumping = false
		is_landing = true
		is_casting_spell = false
		AudioManager.play_sfx_3d("mage/mage_land.wav", global_position, 0.05, -8.0)
		play_animation("Rig_Medium_MovementBasic/Jump_Land")

	if is_landing:
		var landing_length: float = animation_player.current_animation_length
		var landing_position: float = animation_player.current_animation_position

		if landing_position < landing_length - 0.35:
			return

		is_landing = false

		var local_direction: Vector3 = _get_local_movement_input()

		if direction.length() > 0.0:
			if should_run:
				play_animation("Rig_Medium_MovementBasic/Running_A")
			elif local_direction.z > 0.15:
				play_animation("Rig_Medium_MovementBasic/Walking_C")
			elif local_direction.z < -0.15:
				play_animation("Rig_Medium_MovementAdvanced/Walking_Backwards")
			else:
				play_animation("Rig_Medium_MovementBasic/Walking_C")
		else:
			play_animation("Rig_Medium_General/Idle_A")


# HEALTH / DAMAGE


func take_damage(amount: int) -> void:
	if is_dead or amount <= 0:
		return

	health = maxi(0, health - amount)

	update_health_bar()

	if health > 0:
		AudioManager.play_sfx_3d("mage/mage_hurt.wav", global_position, 0.08, -7.0)

	print("Player 1 health: ", health, "/", max_health)

	if health <= 0:
		is_dead = true
		is_hit = false
		is_casting_spell = false
		is_jumping = false
		is_landing = false
		keyboard_cast_requested = false
		velocity = Vector3.ZERO

		# Immediately cancel any active spell charge.
		_cancel_aiming()

		animation_player.stop()
		current_animation = ""
		animation_player.play("Rig_Medium_General/Death_B")
		current_animation = "Rig_Medium_General/Death_B"

		AudioManager.play_sfx_3d("mage/mage_death.wav", global_position, 0.0, -4.0)
		print("Player 1 defeated! Waiting for revival.")

		_notify_game_manager_of_death()
		return

	is_hit = true
	is_casting_spell = false
	play_animation("Rig_Medium_General/Hit_A")


# Notify the shared manager so it can check whether both players are dead.
func _notify_game_manager_of_death() -> void:
	var game_manager: Node = get_node_or_null("/root/GameManager")

	if game_manager == null:
		push_warning("Mage died, but /root/GameManager was not found.")
		return

	if game_manager.has_method("check_team_wipe"):
		game_manager.call_deferred("check_team_wipe")
	else:
		push_warning("GameManager does not have check_team_wipe().")


# HEALTH UI REFRESH


func update_health_bar() -> void:
	# This method allows the upgrade pedestal to notify
	# the Mage when maximum or current health changes.
	#
	# Add your health bar update code here if your UI
	# is controlled directly by this player script.
	pass


# REVIVE


func revive(spawn_position: Vector3) -> void:
	global_position = spawn_position
	velocity = Vector3.ZERO

	# Restore the Mage to her upgraded maximum health.
	health = max_health
	mana = max_mana

	is_dead = false
	is_hit = false
	is_jumping = false
	is_landing = false
	is_casting_spell = false
	keyboard_cast_requested = false

	# Reset aiming state after revival.
	_cancel_aiming()

	animation_player.stop()
	current_animation = ""
	play_animation("Rig_Medium_General/Idle_A")

	update_health_bar()

	AudioManager.play_sfx("mage/mage_revive.wav", 0.0, -4.0)
	print("Player 1 revived with ", health, "/", max_health, " health!")
