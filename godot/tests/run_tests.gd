extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("Running Virelune headless tests...")

	_test_dungeon_progress()
	_test_status_effects()
	_test_mage_upgrades()
	await _test_victory_progress()
	_test_puzzle_controller()
	_test_scene_loading()

	await _test_main_scene()
	await _test_sanctum_enemies()
	await _test_sanctum_puzzles()
	await _test_projectile_effects()
	await _test_health_bar_manager()

	print("Tests complete: %d checks, %d failures." % [_checks, _failures])

	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1

	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		printerr("FAIL: ", message)


func _check_equal(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, expected, actual])


func _check_approx(actual: float, expected: float, message: String) -> void:
	_check(
		is_equal_approx(actual, expected), "%s (expected %s, got %s)" % [message, expected, actual]
	)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _load_scene(path: String) -> Node:
	var packed := load(path) as PackedScene

	_check(packed != null, "loads " + path)

	if packed == null:
		return null

	var instance := packed.instantiate()

	_check(instance != null, "instantiates " + path)

	if instance == null:
		return null

	get_root().add_child(instance)
	current_scene = instance
	await _wait_frames(5)

	return instance


func _free_scene(instance: Node) -> void:
	if is_instance_valid(instance):
		instance.queue_free()

	current_scene = null
	await _wait_frames(3)


func _find_by_script(root: Node, script_name: String) -> Node:
	for node in root.find_children("*", "", true, false):
		var script = node.get_script()

		if script != null and String(script.resource_path).ends_with(script_name):
			return node

	return null


func _make_dummy(arena: Node3D) -> Node3D:
	var dummy = load("res://tests/dummy_enemy.gd").new()

	arena.add_child(dummy)
	dummy.add_to_group("enemies")
	return dummy


func _test_dungeon_progress() -> void:
	var progress_script := load("res://dungeon_progress.gd")

	_check(progress_script != null, "dungeon_progress.gd loads")

	if progress_script == null:
		return

	_check_equal(progress_script.format_time(0.0), "0:00", "format_time handles zero")

	_check_equal(
		progress_script.format_time(59.9), "0:59", "format_time keeps seconds under a minute"
	)

	_check_equal(progress_script.format_time(60.0), "1:00", "format_time rolls over at one minute")

	_check_equal(
		progress_script.format_time(3599.9),
		"59:59",
		"format_time handles the last second of an hour"
	)

	_check_equal(progress_script.DIFFICULTIES.size(), 3, "three difficulty tiers are defined")

	_check_equal(
		progress_script.DUNGEONS[0]["id"],
		"sealed_sanctum",
		"the Sealed Sanctum is the first dungeon"
	)


func _test_status_effects() -> void:
	var status_script := load("res://effects/status_effects.gd")

	_check(status_script != null, "StatusEffects.gd loads")

	if status_script == null:
		return

	_check_approx(
		status_script.get_damage_multiplier(null), 1.0, "missing targets take normal damage"
	)

	var host := Node3D.new()
	var status = status_script.get_for(host)

	_check(status != null, "status effects attach to a target")

	if status == null:
		host.free()
		return

	status.enemy = host
	status.burn_time = 1.0

	_check_approx(
		status_script.get_damage_multiplier(host), 1.25, "burning targets take increased damage"
	)

	status.burn_time = 0.0
	status.freeze_time = 1.0

	_check_approx(
		status_script.get_damage_multiplier(host), 1.5, "frozen targets take shatter damage"
	)

	status.freeze_time = 0.0
	status.ignite(1.0)

	_check(status.is_burning(), "ignite applies a burn")

	status.chill(1.0)

	_check(not status.is_burning(), "ice removes a burn")
	_check(status.is_slowed(), "the first ice hit slows the target")

	status.chill(1.0)

	_check(status.is_frozen(), "the second ice hit freezes the target")

	host.free()


func _test_mage_upgrades() -> void:
	var mage_script := load("res://playable_character/Mage/player_1.gd")

	_check(mage_script != null, "player_1.gd loads")

	if mage_script == null:
		return

	var mage = mage_script.new()

	_check(mage != null, "Mage script instantiates")

	if mage == null:
		return

	_check_equal(mage.get_spell_damage_multiplier(), 1.0, "Mage starts at normal spell damage")

	_check(mage.apply_power_upgrade(1.25), "power upgrade applies to a living Mage")

	_check_approx(mage.get_spell_damage_multiplier(), 1.25, "power upgrade raises spell damage")

	mage.free()


func _test_victory_progress() -> void:
	var progress = get_root().get_node_or_null("DungeonProgress")

	_check(progress != null, "the DungeonProgress autoload is available")

	if progress == null:
		return

	var backup: Dictionary = (progress.get("_clears") as Dictionary).duplicate(true)

	progress.call("begin_run", "sealed_sanctum", 0)

	var before := int(progress.call("clears", "sealed_sanctum", 0))

	var victory_script := load("res://enemies/victory_screen.gd")
	var victory = victory_script.new()

	_check(victory != null, "the victory screen script instantiates")

	if victory == null:
		return

	get_root().add_child(victory)
	await _wait_frames(2)
	victory.call("_record_progress")

	var after := int(progress.call("clears", "sealed_sanctum", 0))

	_check_equal(after, before + 1, "the victory screen records a dungeon clear")

	var last_clear: Dictionary = victory.get("_last_clear")

	_check(not last_clear.is_empty(), "the victory screen keeps the clear result")
	_check_equal(
		String(last_clear.get("dungeon", "")),
		"sealed_sanctum",
		"the clear result has the dungeon id"
	)
	_check_equal(
		bool(last_clear.get("first_clear", false)),
		before == 0,
		"the first-clear flag matches the previous clear count"
	)

	progress.set("_clears", backup)
	progress.set("_run", {})
	progress.call("save_progress")
	victory.free()


func _test_puzzle_controller() -> void:
	var controller_script := load("res://screens/puzzle_controller.gd")

	_check(controller_script != null, "PuzzleController.gd loads")

	if controller_script == null:
		return

	var controller = controller_script.new()

	_check(controller != null, "PuzzleController instantiates")

	if controller == null:
		return

	controller.set_station_in_progress("fire")
	_check_equal(controller.get_station_state("fire"), 1, "fire station enters progress")

	controller.complete_station("fire")
	_check(controller.is_station_complete("fire"), "fire station completes")

	controller.complete_station("ice")
	controller.complete_station("heal")
	_check(controller.is_seal_complete(), "completing all stations completes the seal")

	controller.unlock_gate()
	_check(controller.is_gate_unlocked(), "the ancient gate unlocks after the seal")

	controller.free()


func _test_scene_loading() -> void:
	var scenes: Array[String] = [
		"res://title_screen/title_screen.tscn",
		"res://main.tscn",
		"res://screens/SealedSanctum.tscn",
		"res://enemies/victory_screen.tscn",
		"res://playable_character/Mage/magic_projectile.tscn",
		"res://playable_character/Mage/mage.tscn",
		"res://playable_character/Knight/knight.tscn",
	]

	for scene_path in scenes:
		var packed := load(scene_path) as PackedScene

		_check(packed != null, "loads " + scene_path)

		if packed == null:
			continue

		var instance := packed.instantiate()

		_check(instance != null, "instantiates " + scene_path)

		if instance != null:
			instance.free()


func _test_main_scene() -> void:
	var main := await _load_scene("res://main.tscn")

	if main == null:
		return

	var mage = get_first_node_in_group("player1")
	var knight = get_first_node_in_group("player2")

	_check(mage != null, "main scene creates the Mage")
	_check(knight != null, "main scene creates the Knight")

	if mage != null and knight != null:
		var mage_start: Vector3 = mage.global_position
		var knight_start: Vector3 = knight.global_position

		Input.action_press("move_forward")
		Input.action_press("p2_forward")
		await _wait_frames(20)
		Input.action_release("move_forward")
		Input.action_release("p2_forward")

		_check(
			mage.global_position.distance_to(mage_start) > 0.01,
			"the Mage responds to movement input"
		)
		_check(
			knight.global_position.distance_to(knight_start) > 0.01,
			"the Knight responds to movement input"
		)

	if mage != null:
		_check_equal(
			int(mage.get("health")), int(mage.get("max_health")), "Mage starts at full health"
		)

		mage.call("take_damage", 10)
		_check(int(mage.get("health")) < int(mage.get("max_health")), "Mage takes damage")

		mage.call("take_damage", 9999)
		_check(bool(mage.get("is_dead")), "Mage enters the dead state")

		mage.call("revive", mage.global_position)
		_check(not bool(mage.get("is_dead")), "Mage leaves the dead state on revive")
		_check_equal(
			int(mage.get("health")), int(mage.get("max_health")), "Mage revives at full health"
		)

	if knight != null:
		_check_equal(
			int(knight.get("health")), int(knight.get("max_health")), "Knight starts at full health"
		)

		knight.call("take_damage", 10)
		_check(int(knight.get("health")) < int(knight.get("max_health")), "Knight takes damage")

		knight.call("take_damage", 9999)
		_check(bool(knight.get("is_dead")), "Knight enters the dead state")

		knight.call("revive", knight.global_position)
		_check(not bool(knight.get("is_dead")), "Knight leaves the dead state on revive")
		_check_equal(
			int(knight.get("health")),
			int(knight.get("max_health")),
			"Knight revives at full health"
		)

	var keeper = _find_by_script(main, "dungeon_keeper.gd")

	_check(keeper != null, "the Dungeon Keeper script is attached")

	if keeper != null:
		var dummy_player := Node3D.new()
		var other_body := Node3D.new()

		dummy_player.add_to_group("player1")

		_check(bool(keeper.call("_is_player", dummy_player)), "Dungeon Keeper recognizes players")
		_check(
			not bool(keeper.call("_is_player", other_body)), "Dungeon Keeper ignores other bodies"
		)

		dummy_player.free()
		other_body.free()

	var quest_ui = _find_by_script(main, "quest_master_ui.gd")

	_check(quest_ui != null, "the Quest Master UI is present")

	if quest_ui != null:
		_check(not bool(quest_ui.call("is_open")), "Quest Master UI starts closed")
		quest_ui.call("open")
		await _wait_frames(2)
		_check(bool(quest_ui.call("is_open")), "Quest Master UI opens")

		quest_ui.call("close")
		await _wait_frames(2)
		_check(not bool(quest_ui.call("is_open")), "Quest Master UI closes")
		_check(not paused, "Quest Master UI restores the game after closing")

	await _free_scene(main)


func _test_sanctum_enemies() -> void:
	var sanctum := await _load_scene("res://screens/SealedSanctum.tscn")

	if sanctum == null:
		return

	var rogue = _find_by_script(sanctum, "skeleton_rogue.gd")
	var minion = _find_by_script(sanctum, "skeleton_minion.gd")
	var warrior = _find_by_script(sanctum, "skeleton_warrior.gd")
	var boss = _find_by_script(sanctum, "skeleton_mage.gd")

	_check(rogue != null, "the Sanctum creates a Rogue")
	_check(minion != null, "the Sanctum creates a Minion")
	_check(warrior != null, "the Sanctum creates a Warrior")
	_check(boss != null, "the Sanctum creates the boss")

	if rogue != null:
		var start_health := float(rogue.get("health"))

		_check(float(rogue.get("max_health")) > 0.0, "the Rogue exposes max_health")
		rogue.call("take_damage", 10.0)
		_check(float(rogue.get("health")) < start_health, "the Rogue takes damage")

		rogue.call("take_damage", 9999.0)
		_check(bool(rogue.get("is_dead")), "the Rogue enters the dead state")

	if minion != null:
		var start_health := float(minion.get("health"))

		_check(float(minion.get("max_health")) > 0.0, "the Minion exposes max_health")
		minion.call("take_damage", 5.0)
		_check(float(minion.get("health")) < start_health, "the Minion takes damage")

		minion.call("take_damage", 9999.0)
		_check(bool(minion.get("is_dead")), "the Minion enters the dead state")

	if warrior != null:
		var start_health := float(warrior.get("health"))

		_check(float(warrior.get("max_health")) > 0.0, "the Warrior exposes max_health")
		warrior.call("take_dot_damage", 5.0)
		_check(float(warrior.get("health")) < start_health, "the Warrior takes burn damage")

		warrior.call("take_dot_damage", 9999.0)
		_check(bool(warrior.get("is_dead")), "the Warrior enters the dead state")

	if boss != null:
		boss.set("_state", 2)
		boss.set("health", float(boss.get("max_health")))
		boss.set("ward", 0.0)

		var start_health := float(boss.get("health"))

		_check(float(boss.get("max_health")) > 0.0, "the boss exposes max_health")
		boss.call("take_damage", 10.0)
		_check(float(boss.get("health")) < start_health, "the boss takes damage")

		boss.call("take_dot_damage", 10.0)
		_check(float(boss.get("health")) < start_health - 9.0, "the boss takes burn damage")
		_check(not bool(boss.get("is_dead")), "the boss is alive during the fight")

		_check(not bool(boss.visible), "the boss starts hidden")
		boss.emit_signal("fight_started")
		await _wait_frames(2)
		_check(bool(boss.visible), "the boss becomes visible when the fight starts")

	var bar_manager = _find_by_script(sanctum, "enemy_health_bar_manager.gd")

	_check(bar_manager != null, "the enemy health bar manager is present")

	if bar_manager != null:
		await create_timer(0.4).timeout
		var tracked: Dictionary = bar_manager.get("tracked")

		_check(tracked.size() > 0, "the health bar manager tracks enemies")

	await _free_scene(sanctum)


func _test_sanctum_puzzles() -> void:
	var sanctum := await _load_scene("res://screens/SealedSanctum.tscn")

	if sanctum == null:
		return

	var controller = _find_by_script(sanctum, "puzzle_controller.gd")
	var ice = _find_by_script(sanctum, "ice_shrine.gd")
	var heal = _find_by_script(sanctum, "heal_station.gd")
	var fire = _find_by_script(sanctum, "fire_station.gd")
	var fire_gear = _find_by_script(sanctum, "fire_gear_interaction.gd")

	_check(controller != null, "the Sanctum creates a PuzzleController")
	_check(ice != null, "the Sanctum creates the Ice Shrine")
	_check(heal != null, "the Sanctum creates the Heal Station")
	_check(fire != null, "the Sanctum creates the Fire Station")
	_check(fire_gear != null, "the Sanctum creates the Fire Gear interaction")

	if controller != null and ice != null:
		ice.call("receive_spell", "Fireball")
		_check(not bool(ice.get("channel_frozen")), "the Ice Shrine cannot freeze without water")

		ice.call("start_water")
		_check(bool(ice.get("water_started")), "the Knight can start the water")

		ice.call("receive_spell", "Ice")
		_check(bool(ice.get("channel_frozen")), "the Mage can freeze the flowing water")
		_check(bool(ice.get("lever_enabled")), "freezing the water enables the ice lever")

		ice.call("pull_lever")
		_check(bool(ice.get("shrine_completed")), "the Knight can complete the Ice Shrine")
		_check(controller.is_station_complete("ice"), "the Ice Shrine reports completion")

	if controller != null and heal != null:
		heal.call("receive_spell", "Heal")
		_check_equal(int(heal.get("state")), 0, "the Heal guardian stays dormant before awakening")

		heal.call("awaken")
		_check_equal(int(heal.get("state")), 1, "the Heal guardian awakens")

		heal.call("receive_spell", "Heal")
		_check_equal(int(heal.get("state")), 2, "the Heal guardian is healed")
		_check(controller.is_station_complete("heal"), "the Heal Station reports completion")

	if controller != null and fire != null and fire_gear != null:
		fire.call("ignite_from_spell", "Ice")
		_check(not bool(fire.get("fire_started")), "the furnace ignores the wrong spell")

		fire.call("ignite_from_spell", "Fireball")
		_check(bool(fire.get("fire_started")), "the furnace ignites from Fireball")

		fire_gear.call("align_gear", 0.0)
		_check(controller.is_station_complete("fire"), "the Fire Gear completes the fire station")

	if controller != null:
		_check(controller.is_seal_complete(), "completing all stations completes the seal")

		controller.unlock_gate()
		_check(controller.is_gate_unlocked(), "the ancient gate unlocks after the seal")

	await _free_scene(sanctum)


func _test_projectile_effects() -> void:
	var arena := Node3D.new()
	arena.name = "ProjectileTestArena"
	get_root().add_child(arena)
	current_scene = arena
	await _wait_frames(2)

	var status_script := load("res://effects/status_effects.gd")
	var projectile_scene := (
		load("res://playable_character/Mage/magic_projectile.tscn") as PackedScene
	)
	var dummy := _make_dummy(arena)

	_check(dummy != null, "the projectile test creates a target")
	await _wait_frames(2)

	if dummy != null:
		var fire_projectile = projectile_scene.instantiate()

		arena.add_child(fire_projectile)
		fire_projectile.call("set_spell", "Fireball")
		fire_projectile.call("_land", dummy)
		await _wait_frames(2)

		_check(float(dummy.get("damage_taken")) > 0.0, "Fireball damages a nearby enemy")

		var status = status_script.get_for(dummy)

		_check(status != null and status.is_burning(), "Fireball ignites a nearby enemy")

	var ice_dummy := _make_dummy(arena)
	await _wait_frames(2)

	if ice_dummy != null:
		var ice_projectile = projectile_scene.instantiate()

		arena.add_child(ice_projectile)
		ice_projectile.call("set_spell", "Ice")
		ice_projectile.call("_land", ice_dummy)
		await _wait_frames(2)

		var status = status_script.get_for(ice_dummy)

		_check(status != null and status.is_slowed(), "the first Ice hit slows an enemy")

		var second_ice_projectile = projectile_scene.instantiate()

		arena.add_child(second_ice_projectile)
		second_ice_projectile.call("set_spell", "Ice")
		second_ice_projectile.call("_land", ice_dummy)
		await _wait_frames(2)

		_check(status != null and status.is_frozen(), "the second Ice hit freezes an enemy")

	var heal_projectile = projectile_scene.instantiate()

	arena.add_child(heal_projectile)
	heal_projectile.call("set_spell", "Heal")
	heal_projectile.call("_land", null)
	await _wait_frames(2)

	_check(
		_find_by_script(arena, "heal_zone.gd") != null,
		"the Heal spell creates a healing zone",
	)

	await _free_scene(arena)


func _test_health_bar_manager() -> void:
	var arena := Node3D.new()
	arena.name = "HealthBarTestArena"
	get_root().add_child(arena)
	current_scene = arena
	await _wait_frames(2)

	var manager = load("res://screens/enemy_health_bar_manager.gd").new()
	arena.add_child(manager)
	await _wait_frames(2)

	var dummy := _make_dummy(arena)
	var dummy_id := dummy.get_instance_id()
	await create_timer(0.4).timeout

	var tracked: Dictionary = manager.get("tracked")

	_check(tracked.has(dummy_id), "the health bar manager registers a new enemy")

	dummy.queue_free()
	await create_timer(0.4).timeout

	tracked = manager.get("tracked")
	_check(not tracked.has(dummy_id), "the health bar manager removes a freed enemy")

	await _free_scene(arena)
