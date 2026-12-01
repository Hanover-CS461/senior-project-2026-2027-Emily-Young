extends Node
## Hides the boss until his entrance begins.
## Does not disable collisions or interfere with FightArea.

var boss: Node3D
var _fight_started_connected := false


func _ready() -> void:
	boss = get_parent() as Node3D

	if boss == null:
		push_error("BossSpawnVisibility must be a child of the boss.")
		set_process(false)
		return

	# Hide only the visual. Do NOT disable collision:
	# FightArea must still detect the players.
	boss.visible = false

	if boss.has_signal("fight_started"):
		var callback := Callable(self, "_on_fight_started")

		if not boss.is_connected("fight_started", callback):
			boss.connect("fight_started", callback)

		_fight_started_connected = true
	else:
		push_warning(
			"BossSpawnVisibility: Parent has no fight_started signal."
		)


func _process(_delta: float) -> void:
	if not is_instance_valid(boss):
		return

	# A checkpoint reset returns the boss to DORMANT.
	# Hide him again without changing his collision.
	var current_state = boss.get("_state")

	if current_state == 0:
		if boss.visible:
			boss.visible = false


func _on_fight_started() -> void:
	if not is_instance_valid(boss):
		return

	# The boss's entrance animation has just started.
	boss.visible = true

	print("Veyl: Revealed for entrance animation.")
