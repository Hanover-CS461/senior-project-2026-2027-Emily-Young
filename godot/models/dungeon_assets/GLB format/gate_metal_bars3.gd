extends Node3D

@export var open_height: float = 3.0
@export var open_speed: float = 3.0
@export var debug_interval: float = 1.0

var gate_open: bool = false
var starting_position: Vector3
var debug_timer: float = 0.0

@onready var gate_bars: Node3D = get_node("gate-metal-bars")


func _ready() -> void:
	starting_position = gate_bars.position

	print("\n========== GATE INITIALIZED ==========")
	print("Gate: ", get_path())
	print("Initial gate minions: ", get_tree().get_nodes_in_group("gate_minions").size())

	print_gate_minions()
	print("======================================\n")


func _process(delta: float) -> void:
	if not gate_open:
		debug_timer += delta

		var remaining_minions: Array[Node] = []

		for minion in get_tree().get_nodes_in_group("gate_minions"):
			if not is_instance_valid(minion):
				continue

			if minion.is_queued_for_deletion():
				continue

			remaining_minions.append(minion)

		if debug_timer >= debug_interval:
			debug_timer = 0.0

			print("\nGATE CHECK: ", remaining_minions.size(), " minions remaining.")

			for minion in remaining_minions:
				print("  STILL COUNTING: ", minion.get_path())

		if remaining_minions.is_empty():
			open_gate()

	if gate_open:
		var target_position: Vector3 = starting_position + Vector3(0.0, open_height, 0.0)

		gate_bars.position = gate_bars.position.lerp(target_position, minf(1.0, open_speed * delta))


# ==========================================
# OPEN GATE
# ==========================================


func open_gate() -> void:
	if gate_open:
		return

	gate_open = true
	AudioManager.play_sfx_3d("world/world_metal_gate_open.wav", global_position, 0.0, -5.0)

	print("\n======================================")
	print("ALL GATE MINIONS DEFEATED!")
	print("OPENING GATE!")
	print("======================================\n")

	revive_dead_players()


# ==========================================
# DEBUG
# ==========================================


func print_gate_minions() -> void:
	var minions = get_tree().get_nodes_in_group("gate_minions")

	print("CURRENT GATE MINION GROUP MEMBERS:")

	if minions.is_empty():
		print("  NONE")

	for minion in minions:
		print("  ", minion.get_path())


# ==========================================
# PLAYER REVIVAL
# ==========================================


func revive_dead_players() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("players")

	if players.is_empty():
		players.append_array(get_tree().get_nodes_in_group("player_1"))

		players.append_array(get_tree().get_nodes_in_group("player_2"))

	var revived_any_player: bool = false

	for player: Node in players:
		if not is_instance_valid(player):
			continue

		if not ("is_dead" in player):
			continue

		if not bool(player.get("is_dead")):
			continue

		if player.has_method("revive"):
			if player is Node3D:
				var player_node: Node3D = player as Node3D

				player.call("revive", player_node.global_position)
				revived_any_player = true

	if revived_any_player:
		print("A fallen player has been revived!")
	else:
		print("Gate opened. No dead players needed revival.")
