
extends Node3D

@export var quest_master_ui: QuestMasterUI

var player_in_range: bool = false
var interaction_used: bool = false


func _ready() -> void:
	$InteractionArea.body_entered.connect(_on_body_entered)
	$InteractionArea.body_exited.connect(_on_body_exited)

	if quest_master_ui == null:
		push_warning("Dungeon Keeper: Assign the QuestMasterUI node in the Inspector.")
	else:
		quest_master_ui.closed.connect(_on_quest_master_closed)


func _process(_delta: float) -> void:
	if interaction_used or not player_in_range:
		return

	if quest_master_ui == null:
		return

	if quest_master_ui.is_open():
		return

	# Either player can open the Quest Master.
	var mage_interact: bool = PlayerInput.consume_interaction(1)
	var knight_interact: bool = PlayerInput.consume_interaction(2)

	if mage_interact or knight_interact:
		interaction_used = true
		print("Dungeon Keeper interacted!")

		quest_master_ui.open()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player1") or body.is_in_group("player2"):
		player_in_range = true
		print("Press interact to speak with the Quest Master.")


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player1") or body.is_in_group("player2"):
		call_deferred("_update_player_range")


func _update_player_range() -> void:
	player_in_range = false

	for body in $InteractionArea.get_overlapping_bodies():
		if body.is_in_group("player1") or body.is_in_group("player2"):
			player_in_range = true
			break


func _on_quest_master_closed() -> void:
	interaction_used = false
	print("Quest Master conversation closed.")
