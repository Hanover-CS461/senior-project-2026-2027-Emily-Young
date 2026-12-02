extends CharacterBody3D
## Knight player controller: movement, camera, combat, shield/dodge, interactions, health, death, and revive.

const WALK_SPEED: float = 2.0
const RUN_SPEED: float = 4.0
const JUMP_VELOCITY: float = 4.5
const CAMERA_SENSITIVITY: float = 2.0
const VERTICAL_CAMERA_SENSITIVITY: float = 1.0

const DODGE_SPEED: float = 7.0
const DODGE_DURATION: float = 0.22
const DODGE_COOLDOWN: float = 0.8
const DODGE_RECOVERY: float = 0.12

const LEVER_PULL_ANIMATION: String = "Rig_Medium_Tools/Fishing_Struggling"
const LEVER_PULL_ANGLE: float = 120.0
const LEVER_ROTATION_AXIS: Vector3 = Vector3.BACK
const LEVER_ROTATION_DIRECTION: float = 1.0
const LEVER_MOVEMENT_SPEED: float = 70.0
const LEVER_JOYSTICK_DEADZONE: float = 0.15

const FIRE_GEAR_ANIMATION: String = "Rig_Medium_Tools/Lockpicking"

const SHIELD_BLOCK_ANIMATION: String = "Rig_Medium_CombatMelee/Melee_Block"
const SHIELD_HOLD_ANIMATION: String = "Rig_Medium_CombatMelee/Melee_Blocking"
const SHIELD_ATTACK_ANIMATION: String = "Rig_Medium_CombatMelee/Melee_Block_Attack"
const SHIELD_HIT_ANIMATION: String = "Rig_Medium_CombatMelee/Melee_Block_Hit"

const SHIELD_BASH_DAMAGE: float = 12.0
const SHIELD_BASH_RANGE: float = 2.4
const SHIELD_BASH_ARC_DEGREES: float = 360.0
const PARRY_WINDOW: float = 0.5
const PARRY_RANGE: float = 2.4
const PARRY_ARC_DEGREES: float = 360.0
const PARRY_COUNTER_DAMAGE: float = 1.0

const NORMAL_ATTACK_ANIMATION: String = "Rig_Medium_CombatMelee/Melee_Unarmed_Attack_Punch_A"
const HIT_ANIMATION: String = "Rig_Medium_General/Hit_A"
const IDLE_ANIMATION: String = "Rig_Medium_General/Idle_A"

@onready var animation_player: AnimationPlayer = $Knight/AnimationPlayer
@onready var camera_pivot: Node3D = $CameraPivot
@onready var arduino_knight = ArduinoKnight

var current_animation: String = ""

var is_jumping: bool = false
var is_landing: bool = false
var is_hit: bool = false
var is_dead: bool = false

# Health
var max_health: int = 100
var health: int = 100
var _footstep_timer: float = 0.0
var _shield_loop: AudioStreamPlayer3D

var attack_damage: int = 35
var attack_cooldown: float = 1.0
var attack_timer: float = 0.0
var is_attacking: bool = false
var is_shield_bash: bool = false
var attack_range: float = 1.8

var is_shielding: bool = false
var shield_starting: bool = false
var is_blocking_hit: bool = false
var parry_timer: float = 0.0

var is_dodging: bool = false
var dodge_timer: float = 0.0
var dodge_cooldown_timer: float = 0.0
var dodge_recovery_timer: float = 0.0
var dodge_direction: Vector3 = Vector3.ZERO

# Fire Gear
var near_fire_gear: bool = false
var is_operating_fire_gear: bool = false

# Ice Shrine
var water_inlet_interaction: Area3D = null
var lever_interaction: Area3D = null
var ice_shrine: Node = null
var channel_inlet: Node3D = null
var ice_lever_handle: Node3D = null

# Lever
var is_pulling_lever: bool = false
var lever_start_basis: Basis = Basis.IDENTITY
var lever_current_angle: float = 0.0


func _ready() -> void:
	add_to_group("players")
	add_to_group("player2")

	play_animation(IDLE_ANIMATION)
	update_health_bar()

	_shield_loop = AudioManager.create_loop_3d(
		"knight/knight_shield_hold_loop.ogg", self, "ShieldHoldLoop", 8.0, 30.0
	)

	if _shield_loop != null:
		_shield_loop.volume_db = -12.0

	print("Knight: Waiting for the dungeon and Ice Shrine.")

	await get_tree().process_frame

	while is_inside_tree():
		if (
			not is_instance_valid(water_inlet_interaction)
			or not is_instance_valid(lever_interaction)
		):
			find_ice_shrine()

		if is_instance_valid(water_inlet_interaction) and is_instance_valid(lever_interaction):
			break

		await get_tree().create_timer(0.5, true, false, true).timeout


# HEALTH UI REFRESH


func update_health_bar() -> void:
	# Placeholder for your health UI.
	# The upgrade altar can call this method after
	# changing maximum or current health.
	pass


# COMBINED KEYBOARD + ARDUINO INPUT


func get_combined_movement() -> Vector2:
	var keyboard: Vector2 = Input.get_vector("p2_left", "p2_right", "p2_forward", "p2_backward")

	var controller: Vector2 = Vector2.ZERO

	if is_instance_valid(arduino_knight):
		controller = arduino_knight.get_movement()

	var combined: Vector2 = keyboard + controller

	if combined.length() > 1.0:
		combined = combined.normalized()

	return combined


func get_combined_look() -> Vector2:
	var keyboard_look: Vector2 = Vector2(
		(
			float(Input.is_action_pressed("p2_look_right"))
			- float(Input.is_action_pressed("p2_look_left"))
		),
		(
			float(Input.is_action_pressed("p2_look_down"))
			- float(Input.is_action_pressed("p2_look_up"))
		)
	)

	var controller_look: Vector2 = Vector2.ZERO

	if is_instance_valid(arduino_knight):
		controller_look = arduino_knight.get_look()

	var combined: Vector2 = keyboard_look + controller_look

	if combined.length() > 1.0:
		combined = combined.normalized()

	return combined


func is_sprinting() -> bool:
	var keyboard_sprint: bool = Input.is_action_pressed("p2_run")
	var controller_sprint: bool = false

	if is_instance_valid(arduino_knight):
		controller_sprint = arduino_knight.sprint

	return keyboard_sprint or controller_sprint


func is_shield_held() -> bool:
	var keyboard_shield: bool = Input.is_action_pressed("p2_shield")
	var controller_shield: bool = false

	if is_instance_valid(arduino_knight):
		controller_shield = arduino_knight.shield

	return keyboard_shield or controller_shield


func is_dodge_requested() -> bool:
	var keyboard_dodge: bool = Input.is_action_just_pressed("p2_dodge")
	var controller_dodge: bool = false

	if is_instance_valid(arduino_knight):
		controller_dodge = arduino_knight.dodge_pressed

	if controller_dodge:
		arduino_knight.dodge_pressed = false

	return keyboard_dodge or controller_dodge


# FIND ICE SHRINE


func find_ice_shrine() -> void:
	var root: Node = get_tree().root

	var found_node: Node = root.find_child("WaterInletInteraction", true, false)

	if found_node == null:
		found_node = root.find_child("IceShrineInteraction", true, false)

	if found_node == null:
		return

	if not found_node is Area3D:
		push_warning("Knight: Water inlet interaction is not an Area3D.")
		return

	water_inlet_interaction = found_node as Area3D
	ice_shrine = water_inlet_interaction

	var shrine_parent: Node = water_inlet_interaction.get_parent()
	if shrine_parent == null:
		return

	var lever_node: Node = shrine_parent.find_child("LeverInteraction", true, false)

	if lever_node == null:
		push_warning("Knight: Could not find LeverInteraction.")
		return

	if not lever_node is Area3D:
		push_warning("Knight: LeverInteraction is not an Area3D.")
		return

	lever_interaction = lever_node as Area3D

	water_inlet_interaction.monitoring = true
	lever_interaction.monitoring = true

	for layer: int in range(1, 33):
		water_inlet_interaction.set_collision_mask_value(layer, true)
		lever_interaction.set_collision_mask_value(layer, true)

	var puzzle_room: Node = shrine_parent

	while puzzle_room != null:
		if puzzle_room.name in ["PuzzleRoom", "PuzzleRoom1"]:
			break
		puzzle_room = puzzle_room.get_parent()

	if puzzle_room == null:
		puzzle_room = shrine_parent

	channel_inlet = puzzle_room.find_child("Channel_Inlet", true, false) as Node3D

	ice_lever_handle = puzzle_room.find_child("Ice_Lever_Handle", true, false) as Node3D

	if is_instance_valid(ice_lever_handle):
		print("Knight: Ice lever handle found.")
	else:
		push_warning("Knight: Could not find Ice_Lever_Handle.")

	print("Knight: Ice Shrine found.")
	print("Knight: Water inlet interaction ready.")
	print("Knight: Lever interaction ready.")


# INTERACTION INPUT


func interaction_just_pressed() -> bool:
	var keyboard_pressed: bool = Input.is_action_just_pressed("p2_interact")

	if not is_instance_valid(arduino_knight):
		return keyboard_pressed

	if arduino_knight.has_method("consume_interaction"):
		if arduino_knight.consume_interaction():
			return true
	elif arduino_knight.interact_pressed:
		arduino_knight.interact_pressed = false
		return true

	return keyboard_pressed


func handle_interaction() -> void:
	print("Knight: Player 2 interaction detected!")

	# Try the Healing Station before checking the Ice Shrine.
	for station: Node in get_tree().get_nodes_in_group("heal_station"):
		if station.has_method("handle_knight_interaction"):
			if station.call("handle_knight_interaction", self):
				return

	if (
		not is_instance_valid(water_inlet_interaction)
		or not is_instance_valid(lever_interaction)
		or not is_instance_valid(ice_shrine)
	):
		find_ice_shrine()

	if (
		not is_instance_valid(water_inlet_interaction)
		or not is_instance_valid(lever_interaction)
		or not is_instance_valid(ice_shrine)
	):
		print("Knight: Ice Shrine interaction areas are not ready.")
		return

	var inside_water_area: bool = (
		water_inlet_interaction.monitoring
		and water_inlet_interaction.get_overlapping_bodies().has(self)
	)

	var inside_lever_area: bool = (
		lever_interaction.monitoring and lever_interaction.get_overlapping_bodies().has(self)
	)

	if inside_water_area:
		if bool(ice_shrine.get("shrine_completed")):
			print("Knight: The Ice Shrine is already complete!")
			return

		if not ice_shrine.has_method("start_water"):
			push_error("Knight: Ice Shrine is missing start_water().")
			return

		if not bool(ice_shrine.get("water_started")):
			ice_shrine.call("start_water")
		else:
			print("Knight: The water is already flowing.")
			print("Knight: The Mage must freeze it before using the lever.")
		return

	if inside_lever_area:
		if bool(ice_shrine.get("shrine_completed")):
			print("Knight: The Ice Shrine is already complete!")
			return

		if not bool(ice_shrine.get("water_started")):
			print("Knight: Start the water at the water inlet first!")
			return

		if not bool(ice_shrine.get("channel_frozen")):
			print("Knight: The Mage must freeze the flowing water first!")
			return

		if not bool(ice_shrine.get("lever_enabled")):
			print("Knight: The Ice Shrine lever is still locked.")
			return

		if not ice_shrine.has_method("pull_lever"):
			push_error("Knight: Ice Shrine is missing pull_lever().")
			return

		start_lever_pull()
		return

	print("Knight: No Ice Shrine interaction at this position.")


# ICE LEVER


func start_lever_pull() -> void:
	if is_pulling_lever:
		return

	if not is_instance_valid(ice_lever_handle):
		push_warning("Knight: Cannot pull lever; handle was not found.")
		return

	is_pulling_lever = true
	velocity = Vector3.ZERO
	lever_current_angle = 0.0
	AudioManager.play_sfx_3d("knight/knight_lever_pull.wav", global_position, 0.04, -5.0)

	is_jumping = false
	is_landing = false
	is_attacking = false
	is_shield_bash = false
	is_shielding = false
	shield_starting = false
	is_blocking_hit = false
	parry_timer = 0.0
	is_hit = false
	is_dodging = false
	dodge_timer = 0.0
	dodge_recovery_timer = 0.0

	lever_start_basis = ice_lever_handle.transform.basis

	if animation_player.has_animation(LEVER_PULL_ANIMATION):
		animation_player.play(LEVER_PULL_ANIMATION)
		current_animation = LEVER_PULL_ANIMATION
	else:
		push_warning("Knight: Lever-pulling animation was not found.")

	print("Knight: Use the movement joystick or arrow keys to operate the lever.")


func update_lever_pull(delta: float) -> void:
	hold_player_in_place(delta)

	if not is_instance_valid(ice_lever_handle):
		push_warning("Knight: Lever handle disappeared.")
		is_pulling_lever = false
		current_animation = ""
		return

	if (
		animation_player.has_animation(LEVER_PULL_ANIMATION)
		and animation_player.current_animation != LEVER_PULL_ANIMATION
	):
		animation_player.play(LEVER_PULL_ANIMATION)
		current_animation = LEVER_PULL_ANIMATION

	var joystick: Vector2 = get_combined_movement()

	if joystick.y < -LEVER_JOYSTICK_DEADZONE:
		lever_current_angle -= LEVER_MOVEMENT_SPEED * delta
	elif joystick.y > LEVER_JOYSTICK_DEADZONE:
		lever_current_angle += LEVER_MOVEMENT_SPEED * delta

	lever_current_angle = clampf(lever_current_angle, 0.0, LEVER_PULL_ANGLE)

	var axis: Vector3 = LEVER_ROTATION_AXIS.normalized()

	if axis.length_squared() > 0.0:
		ice_lever_handle.transform.basis = (
			lever_start_basis
			* Basis(axis, deg_to_rad(lever_current_angle * LEVER_ROTATION_DIRECTION))
		)

	if lever_current_angle >= LEVER_PULL_ANGLE:
		finish_lever_pull()


func finish_lever_pull() -> void:
	if not is_pulling_lever:
		return

	lever_current_angle = LEVER_PULL_ANGLE

	if is_instance_valid(ice_lever_handle):
		var axis: Vector3 = LEVER_ROTATION_AXIS.normalized()

		if axis.length_squared() > 0.0:
			ice_lever_handle.transform.basis = (
				lever_start_basis
				* Basis(axis, deg_to_rad(LEVER_PULL_ANGLE * LEVER_ROTATION_DIRECTION))
			)

	is_pulling_lever = false

	if is_instance_valid(ice_shrine) and ice_shrine.has_method("pull_lever"):
		ice_shrine.call("pull_lever")
		print("Knight: Lever reached 120 degrees. Ice Shrine completed!")
	else:
		push_error("Knight: Could not complete the Ice Shrine.")

	current_animation = ""
	play_animation(IDLE_ANIMATION)


# ANIMATION HELPER


func play_animation(animation_name: String) -> void:
	if is_pulling_lever or is_operating_fire_gear:
		return

	if not animation_player.has_animation(animation_name):
		push_warning("Knight: Animation not found: " + animation_name)
		current_animation = ""
		return

	if current_animation != animation_name:
		animation_player.play(animation_name)
		current_animation = animation_name


# STATIONARY MODE


func hold_player_in_place(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0

	if not is_on_floor():
		velocity.y -= get_gravity().length() * delta
	else:
		velocity.y = 0.0

	move_and_slide()


# MAIN PHYSICS


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return

	var interaction_pressed: bool = interaction_just_pressed()

	if is_dead:
		velocity.x = 0.0
		velocity.z = 0.0

		if not is_on_floor():
			velocity += get_gravity() * delta

		move_and_slide()
		return

	_update_hit_state()

	if parry_timer > 0.0:
		parry_timer = maxf(parry_timer - delta, 0.0)

	if _handle_special_modes(delta, interaction_pressed):
		return

	if _update_dodge_state(delta):
		return

	if attack_timer > 0.0:
		attack_timer -= delta

	var shield_held: bool = _update_shield_state()

	if _update_attack(shield_held):
		return

	_update_look(delta)

	if not is_on_floor():
		velocity += get_gravity() * delta

	var direction: Vector3 = _get_movement_direction()

	_update_jump()
	_update_movement(direction)
	move_and_slide()
	_update_footsteps(delta, direction)
	_update_landing(direction)


func _update_hit_state() -> void:
	if (
		is_hit
		and (
			animation_player.current_animation != HIT_ANIMATION
			or (
				animation_player.current_animation_position
				>= animation_player.current_animation_length - 0.05
			)
		)
	):
		is_hit = false
		current_animation = ""


func _handle_special_modes(delta: float, interaction_pressed: bool) -> bool:
	if is_operating_fire_gear:
		_hold_in_fire_gear(delta)
		return true

	if is_pulling_lever:
		update_lever_pull(delta)
		return true

	if interaction_pressed:
		handle_interaction()

		if is_operating_fire_gear:
			_hold_in_fire_gear(delta)
			return true

		if is_pulling_lever:
			update_lever_pull(delta)
			return true

	return false


func _hold_in_fire_gear(delta: float) -> void:
	hold_player_in_place(delta)

	if (
		animation_player.has_animation(FIRE_GEAR_ANIMATION)
		and animation_player.current_animation != FIRE_GEAR_ANIMATION
	):
		animation_player.play(FIRE_GEAR_ANIMATION)
		current_animation = FIRE_GEAR_ANIMATION


func _update_dodge_state(delta: float) -> bool:
	if dodge_cooldown_timer > 0.0:
		dodge_cooldown_timer -= delta

	if is_dodging:
		dodge_timer -= delta
		velocity.x = dodge_direction.x * DODGE_SPEED
		velocity.z = dodge_direction.z * DODGE_SPEED
		move_and_slide()

		if dodge_timer <= 0.0:
			is_dodging = false
			dodge_recovery_timer = DODGE_RECOVERY
			velocity.x = 0.0
			velocity.z = 0.0

		return true

	if dodge_recovery_timer > 0.0:
		dodge_recovery_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0

		if dodge_recovery_timer <= 0.0:
			dodge_recovery_timer = 0.0

		return true

	if (
		dodge_cooldown_timer <= 0.0
		and not is_jumping
		and not is_landing
		and not is_attacking
		and not is_shielding
		and not is_hit
		and is_dodge_requested()
	):
		start_dodge()
		return true

	return false


func _update_shield_state() -> bool:
	var shield_held: bool = is_shield_held()

	if shield_held and not is_attacking and not is_jumping and not is_landing and not is_hit:
		if not is_shielding:
			is_shielding = true
			shield_starting = true
			is_blocking_hit = false
			parry_timer = PARRY_WINDOW
			AudioManager.play_sfx_3d("knight/knight_shield_raise.wav", global_position, 0.04, -7.0)

			if is_instance_valid(_shield_loop):
				_shield_loop.play()

			play_animation(SHIELD_BLOCK_ANIMATION)

		elif is_blocking_hit:
			pass

		elif shield_starting:
			if animation_player.current_animation != SHIELD_BLOCK_ANIMATION:
				play_animation(SHIELD_BLOCK_ANIMATION)

			var block_length: float = animation_player.current_animation_length
			var block_position: float = animation_player.current_animation_position

			if (
				animation_player.current_animation == SHIELD_BLOCK_ANIMATION
				and block_position >= block_length - 0.05
			):
				shield_starting = false
				play_animation(SHIELD_HOLD_ANIMATION)

		elif animation_player.current_animation != SHIELD_HOLD_ANIMATION:
			play_animation(SHIELD_HOLD_ANIMATION)

	else:
		if not shield_held and is_shielding:
			is_shielding = false
			shield_starting = false
			is_blocking_hit = false
			parry_timer = 0.0

			if is_instance_valid(_shield_loop):
				_shield_loop.stop()

	if is_blocking_hit:
		if animation_player.current_animation != SHIELD_HIT_ANIMATION:
			is_blocking_hit = false

		elif (
			animation_player.current_animation_position
			>= animation_player.current_animation_length - 0.05
		):
			is_blocking_hit = false

			if shield_held and is_shielding:
				shield_starting = false
				play_animation(SHIELD_HOLD_ANIMATION)
			else:
				is_shielding = false
				shield_starting = false

	return shield_held


func _update_attack(shield_held: bool) -> bool:
	var controller_attack: bool = false

	if is_instance_valid(arduino_knight):
		controller_attack = arduino_knight.attack_pressed

	var shield_bash_held: bool = is_shielding and Input.is_action_pressed("p2_attack")

	if (
		(Input.is_action_just_pressed("p2_attack") or controller_attack or shield_bash_held)
		and attack_timer <= 0.0
		and not is_attacking
		and not is_hit
	):
		if is_instance_valid(arduino_knight):
			arduino_knight.attack_pressed = false

		attack()
		return true

	if is_attacking:
		var attack_length: float = animation_player.current_animation_length
		var attack_position: float = animation_player.current_animation_position

		if attack_position < attack_length:
			return true

		var hit_enemy: bool = false

		if is_shield_bash:
			hit_enemy = _perform_shield_bash()
		else:
			var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")

			for enemy: Node in enemies:
				if not is_instance_valid(enemy):
					continue

				if not enemy is Node3D:
					continue

				var enemy_node: Node3D = enemy as Node3D
				var distance: float = global_position.distance_to(enemy_node.global_position)

				if distance <= attack_range and enemy.has_method("take_damage"):
					var combo: float = StatusEffects.get_damage_multiplier(enemy)
					enemy.call("take_damage", float(attack_damage) * combo)
					print("Knight hits enemy! (x", combo, ")")
					hit_enemy = true
					break

		if hit_enemy:
			AudioManager.play_sfx_3d("knight/knight_hit_enemy.wav", global_position, 0.06, -5.0)
		else:
			AudioManager.play_sfx_3d("knight/knight_miss.wav", global_position, 0.08, -9.0)
			print("Knight missed!")

		is_attacking = false
		is_shield_bash = false
		attack_timer = attack_cooldown

		if shield_held and is_shielding:
			shield_starting = false
			is_blocking_hit = false
			play_animation(SHIELD_HOLD_ANIMATION)
		else:
			play_animation(IDLE_ANIMATION)

		return true

	return false


func _update_look(delta: float) -> void:
	var look: Vector2 = get_combined_look()

	if look.length() > 0.0:
		rotate_y(-look.x * CAMERA_SENSITIVITY * delta)
		camera_pivot.rotate_x(look.y * VERTICAL_CAMERA_SENSITIVITY * delta)
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, -0.4, 0.4)


func _get_movement_direction() -> Vector3:
	var joystick: Vector2 = get_combined_movement()
	var direction: Vector3 = Vector3.ZERO

	if joystick.length() > 0.0:
		direction.x = -joystick.x
		direction.z = -joystick.y
		direction = direction.normalized()
		direction = transform.basis * direction
		direction.y = 0.0
		direction = direction.normalized()

	return direction


func _update_jump() -> void:
	var jump_requested: bool = Input.is_action_just_pressed("p2_jump")

	if is_instance_valid(arduino_knight):
		if arduino_knight.jump_pressed:
			jump_requested = true
			arduino_knight.jump_pressed = false

	if jump_requested and is_on_floor() and not is_landing and not is_shielding and not is_hit:
		velocity.y = JUMP_VELOCITY
		is_jumping = true
		AudioManager.play_sfx_3d("knight/knight_jump.wav", global_position, 0.05, -8.0)
		play_animation("Rig_Medium_MovementBasic/Jump_Start")


func _update_movement(direction: Vector3) -> void:
	var joystick: Vector2 = get_combined_movement()

	if direction.length() > 0.0:
		var sprinting: bool = is_sprinting()

		if sprinting:
			velocity.x = direction.x * RUN_SPEED
			velocity.z = direction.z * RUN_SPEED

			if not is_jumping and not is_landing and not is_shielding and not is_hit:
				if joystick.y < -0.15:
					play_animation("Rig_Medium_MovementBasic/Running_B")
				else:
					play_animation("Rig_Medium_MovementAdvanced/Walking_Backwards")
		else:
			velocity.x = direction.x * WALK_SPEED
			velocity.z = direction.z * WALK_SPEED

			if not is_jumping and not is_landing and not is_shielding and not is_hit:
				if joystick.y < -0.15:
					play_animation("Rig_Medium_MovementBasic/Walking_B")
				else:
					play_animation("Rig_Medium_MovementAdvanced/Walking_Backwards")
	else:
		velocity.x = 0.0
		velocity.z = 0.0

		if not is_jumping and not is_landing and not is_shielding and not is_hit:
			play_animation(IDLE_ANIMATION)


func _update_footsteps(delta: float, direction: Vector3) -> void:
	if direction.length() <= 0.0 or not is_on_floor() or is_dead:
		return

	_footstep_timer -= delta

	if _footstep_timer > 0.0:
		return

	_footstep_timer = 0.28 if is_sprinting() else 0.42

	var steps: Array[String] = [
		"knight/knight_footstep_1.wav",
		"knight/knight_footstep_2.wav",
		"knight/knight_footstep_3.wav",
	]

	AudioManager.play_sfx_3d(steps.pick_random(), global_position, 0.08, -14.0)


func _update_landing(direction: Vector3) -> void:
	if is_jumping and is_on_floor():
		is_jumping = false
		is_landing = true
		AudioManager.play_sfx_3d("knight/knight_land.wav", global_position, 0.05, -8.0)
		play_animation("Rig_Medium_MovementBasic/Jump_Land")

	if is_landing:
		var land_length: float = animation_player.current_animation_length
		var land_position: float = animation_player.current_animation_position

		if land_position >= land_length - 0.05:
			is_landing = false

			if direction.length() > 0.0:
				play_animation("Rig_Medium_MovementBasic/Walking_B")
			else:
				play_animation(IDLE_ANIMATION)


# DODGE


func start_dodge() -> void:
	is_dodging = true
	AudioManager.play_sfx_3d("knight/knight_dodge.wav", global_position, 0.05, -7.0)
	dodge_timer = DODGE_DURATION
	dodge_cooldown_timer = DODGE_COOLDOWN

	var movement: Vector2 = get_combined_movement()
	var direction: Vector3 = Vector3.ZERO

	if movement.length() > 0.0:
		direction.x = -movement.x
		direction.z = -movement.y
		direction = direction.normalized()
		dodge_direction = (transform.basis * direction).normalized()
	else:
		dodge_direction = -transform.basis.z

	print("Knight dodges!")


# FIRE GEAR MODE


func set_near_fire_gear(is_near: bool) -> void:
	near_fire_gear = is_near


func start_fire_gear_mode() -> void:
	if is_dead or is_operating_fire_gear:
		return

	is_operating_fire_gear = true
	velocity = Vector3.ZERO

	is_dodging = false
	dodge_timer = 0.0
	dodge_recovery_timer = 0.0
	is_attacking = false
	is_shield_bash = false
	is_jumping = false
	is_landing = false
	is_shielding = false
	shield_starting = false
	is_blocking_hit = false
	parry_timer = 0.0
	is_hit = false

	if animation_player.has_animation(FIRE_GEAR_ANIMATION):
		animation_player.play(FIRE_GEAR_ANIMATION)
		current_animation = FIRE_GEAR_ANIMATION
	else:
		push_warning("Knight: Fire Gear animation not found: " + FIRE_GEAR_ANIMATION)

	print("Knight: Started operating the Fire Gear.")


func stop_fire_gear_mode() -> void:
	is_operating_fire_gear = false

	velocity = Vector3.ZERO
	is_jumping = false
	is_landing = false
	is_attacking = false
	is_shield_bash = false
	is_shielding = false
	shield_starting = false
	is_blocking_hit = false
	parry_timer = 0.0
	is_hit = false
	is_dodging = false
	dodge_timer = 0.0
	dodge_recovery_timer = 0.0

	current_animation = ""

	if animation_player.has_animation(IDLE_ANIMATION):
		animation_player.play(IDLE_ANIMATION)
		current_animation = IDLE_ANIMATION

	print("Knight: Fire Gear mode ended. Movement restored.")


# COMBAT


func attack() -> void:
	is_attacking = true
	is_shield_bash = is_shielding
	AudioManager.play_sfx_3d("knight/knight_attack_swing.wav", global_position, 0.06, -7.0)

	if is_shielding:
		play_animation(SHIELD_ATTACK_ANIMATION)
	else:
		play_animation(NORMAL_ATTACK_ANIMATION)


func _perform_shield_bash() -> bool:
	var hits: int = _hit_enemies_in_arc(
		SHIELD_BASH_RANGE, SHIELD_BASH_ARC_DEGREES, SHIELD_BASH_DAMAGE
	)

	if hits > 0:
		AudioManager.play_sfx_3d("knight/knight_shield_block.wav", global_position, 0.03, -3.0)
		_spawn_shield_flash(Color(1.0, 0.72, 0.3), SHIELD_BASH_RANGE)
		print("Knight shield bashes ", hits, " enemies!")

	return hits > 0


func _spawn_shield_flash(color: Color, radius: float) -> void:
	var scene := get_tree().current_scene

	if scene == null:
		return

	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 1.0
	flash_mesh.height = 2.0
	flash_mesh.radial_segments = 16
	flash_mesh.rings = 8

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(color.r, color.g, color.b, 0.7)

	var flash := MeshInstance3D.new()
	flash.mesh = flash_mesh
	flash.material_override = material

	scene.add_child(flash)
	flash.global_position = global_position + Vector3.UP
	flash.scale = Vector3.ONE * 0.2

	var tween := flash.create_tween().set_parallel(true)
	tween.tween_property(flash, "scale", Vector3.ONE * radius, 0.3)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.3)
	tween.chain().tween_callback(flash.queue_free)


func _hit_enemies_in_arc(radius: float, arc_degrees: float, damage: float) -> int:
	var hits: int = 0
	var forward: Vector3 = -global_transform.basis.z
	var minimum_dot: float = cos(deg_to_rad(arc_degrees * 0.5))

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy is Node3D:
			continue

		var enemy_node: Node3D = enemy as Node3D

		if enemy_node.get("is_dead") == true or not enemy.has_method("take_damage"):
			continue

		var offset: Vector3 = enemy_node.global_position - global_position
		var flat_offset: Vector3 = Vector3(offset.x, 0.0, offset.z)

		if flat_offset.length() > radius:
			continue

		if flat_offset.length() > 0.001 and forward.dot(flat_offset.normalized()) < minimum_dot:
			continue

		if enemy.has_method("flinch"):
			enemy.call("flinch")

		var combo: float = StatusEffects.get_damage_multiplier(enemy)
		enemy.call("take_damage", damage * combo)

		hits += 1

	return hits


func take_damage(amount: int) -> void:
	if is_dead or is_pulling_lever or is_operating_fire_gear or amount <= 0:
		return

	if is_shielding:
		var perfect_parry: bool = parry_timer > 0.0
		parry_timer = 0.0
		AudioManager.play_sfx_3d("knight/knight_shield_block.wav", global_position, 0.04, -4.0)
		is_blocking_hit = true
		is_hit = false
		is_attacking = false
		is_shield_bash = false
		shield_starting = false

		if perfect_parry:
			var parried: int = _hit_enemies_in_arc(
				PARRY_RANGE, PARRY_ARC_DEGREES, PARRY_COUNTER_DAMAGE
			)

			_spawn_shield_flash(Color(0.55, 0.9, 1.0), PARRY_RANGE)
			print("Knight perfect parries ", parried, " enemies!")

		if animation_player.has_animation(SHIELD_HIT_ANIMATION):
			animation_player.play(SHIELD_HIT_ANIMATION)
			current_animation = SHIELD_HIT_ANIMATION

			if not perfect_parry:
				print("Knight blocks the incoming hit!")
		else:
			push_warning("Knight: Shield hit animation not found: " + SHIELD_HIT_ANIMATION)

		return

	health = maxi(0, health - amount)
	update_health_bar()

	if health > 0:
		AudioManager.play_sfx_3d("knight/knight_hurt.wav", global_position, 0.08, -7.0)

	print("Knight health: ", health, "/", max_health)

	if health <= 0:
		is_dead = true
		velocity = Vector3.ZERO

		is_hit = false
		is_jumping = false
		is_landing = false
		is_attacking = false
		is_shield_bash = false
		is_shielding = false
		shield_starting = false
		is_blocking_hit = false
		parry_timer = 0.0
		is_dodging = false
		is_pulling_lever = false
		is_operating_fire_gear = false

		dodge_timer = 0.0
		dodge_cooldown_timer = 0.0
		dodge_recovery_timer = 0.0
		dodge_direction = Vector3.ZERO
		attack_timer = 0.0
		lever_current_angle = 0.0

		animation_player.stop()
		current_animation = ""

		if animation_player.has_animation("Rig_Medium_General/Death_A"):
			animation_player.play("Rig_Medium_General/Death_A")
			current_animation = "Rig_Medium_General/Death_A"
		else:
			push_warning("Knight: Death animation not found.")

		AudioManager.play_sfx_3d("knight/knight_death.wav", global_position, 0.0, -4.0)
		print("Player 2 defeated! Waiting for revival.")

		_notify_game_manager_of_death()
		return

	if animation_player.has_animation(HIT_ANIMATION):
		is_hit = true
		animation_player.play(HIT_ANIMATION)
		current_animation = HIT_ANIMATION
	else:
		is_hit = false
		current_animation = ""
		push_warning("Knight: Hit animation not found: " + HIT_ANIMATION)


# Notify the shared manager so it can check whether both players are dead.
func _notify_game_manager_of_death() -> void:
	var game_manager: Node = get_node_or_null("/root/GameManager")

	if game_manager == null:
		push_warning("Knight died, but /root/GameManager was not found.")
		return

	if game_manager.has_method("check_team_wipe"):
		game_manager.call_deferred("check_team_wipe")
	else:
		push_warning("GameManager does not have check_team_wipe().")


# REVIVE


func revive(spawn_position: Vector3) -> void:
	# Do not check is_dead here.
	# A checkpoint scene reload creates new players whose
	# is_dead value is already false.
	global_position = spawn_position
	velocity = Vector3.ZERO

	# Restore the Knight to his upgraded maximum health.
	health = max_health

	is_dead = false
	is_jumping = false
	is_landing = false
	is_hit = false
	is_attacking = false
	is_shield_bash = false
	is_shielding = false
	shield_starting = false
	is_blocking_hit = false
	parry_timer = 0.0
	is_dodging = false
	is_pulling_lever = false
	is_operating_fire_gear = false

	dodge_timer = 0.0
	dodge_cooldown_timer = 0.0
	dodge_recovery_timer = 0.0
	dodge_direction = Vector3.ZERO
	attack_timer = 0.0
	lever_current_angle = 0.0

	animation_player.stop()
	current_animation = ""
	play_animation(IDLE_ANIMATION)

	update_health_bar()

	AudioManager.play_sfx("knight/knight_revive.wav", 0.0, -4.0)
	print("Player 2 revived with ", health, "/", max_health, " health!")
