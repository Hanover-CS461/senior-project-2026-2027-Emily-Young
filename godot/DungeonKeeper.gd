
extends Node3D

@export var quest_master_ui: QuestMasterUI

var player_in_range: bool = false
var interaction_used: bool = false

@onready var interaction_area: Area3D = get_node_or_null(
	"InteractionArea"
) as Area3D


func _ready() -> void:
	print("DUNGEON KEEPER: Ready. Node path: ", get_path())

	if interaction_area == null:
		push_error(
			"Dungeon Keeper: InteractionArea is missing or is not an Area3D."
		)
		return

	interaction_area.body_entered.connect(_on_body_entered)
	interaction_area.body_exited.connect(_on_body_exited)

	if quest_master_ui == null:
		push_warning(
			"Dungeon Keeper: Assign the QuestMasterUI node in the Inspector."
		)
	else:
		print(
			"DUNGEON KEEPER: Quest Master assigned: ",
			quest_master_ui.get_path()
		)

		if not quest_master_ui.closed.is_connected(
			_on_quest_master_closed
		):
			quest_master_ui.closed.connect(
				_on_quest_master_closed
			)


func _process(_delta: float) -> void:
	if interaction_used:
		return

	if not player_in_range:
		return

	if quest_master_ui == null:
		return

	if quest_master_ui.is_open():
		return

	var mage_interact: bool = PlayerInput.consume_interaction(1)
	var knight_interact: bool = PlayerInput.consume_interaction(2)

	if mage_interact or knight_interact:
		print("DUNGEON KEEPER: Interaction detected.")
		print("DUNGEON KEEPER: Opening Quest Master UI.")

		quest_master_ui.open()

		if quest_master_ui.is_open():
			interaction_used = true
			print("DUNGEON KEEPER: Quest Master opened successfully.")
		else:
			print(
				"DUNGEON KEEPER: Quest Master did not open. "
				+ "Check the QuestMasterUI errors above."
			)


func _on_body_entered(body: Node3D) -> void:
	if _is_player(body):
		player_in_range = true
		print("Press interact to enter the Sealed Sanctum.")


func _on_body_exited(body: Node3D) -> void:
	if _is_player(body):
		call_deferred("_update_player_range")


func _update_player_range() -> void:
	player_in_range = false

	if interaction_area == null:
		return

	for body in interaction_area.get_overlapping_bodies():
		if _is_player(body):
			player_in_range = true
			break


func _is_player(body: Node3D) -> bool:
	return (
		body.is_in_group("player1")
		or body.is_in_group("player2")
	)


func _on_quest_master_closed() -> void:
	interaction_used = false
	print("DUNGEON KEEPER: Quest Master interaction reset.")
