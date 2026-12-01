extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("Running Virelune headless tests...")

	_test_dungeon_progress()
	_test_status_effects()
	_test_mage_upgrades()
	_test_scene_loading()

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
	var status_script := load("res://StatusEffects.gd")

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

	status.burn_time = 1.0

	_check_approx(
		status_script.get_damage_multiplier(host), 1.25, "burning targets take increased damage"
	)

	status.burn_time = 0.0
	status.freeze_time = 1.0

	_check_approx(
		status_script.get_damage_multiplier(host), 1.5, "frozen targets take shatter damage"
	)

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
