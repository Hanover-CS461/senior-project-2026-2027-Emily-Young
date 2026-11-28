extends StaticBody3D
## The Soul Phylactery - spawned by skeleton_mage.gd while Veyl is a pile of bones.
## Destroy it before he reassembles and he cannot return.
## Everything (collision, crystal mesh, light) is built in code, so no scene is needed.
##
## It answers to the usual damage method names, so your existing player attacks
## (magic projectile / knight swing) should hurt it exactly like any other enemy.

signal damaged(current: float, maximum: float)
signal destroyed

var max_health := 90.0
var health := 90.0
var tint := Color(1.0, 0.62, 0.2)
var world_size := 1.0          ## 1.0 = about 1.1 m tall crystal

var _gem: Node3D
var _ring: MeshInstance3D
var _light: OmniLight3D
var _mats: Array[StandardMaterial3D] = []
var _t := 0.0
var _base_y := 0.0
var _flash := 0.0
var _dead := false


## Call BEFORE add_child().
func setup(hp: float, color: Color, size_scale: float = 1.0) -> void:
	max_health = hp
	health = hp
	tint = color
	world_size = size_scale


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("boss_phylactery")

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.5 * world_size
	col.shape = sph
	col.position = Vector3(0, 0.0, 0)
	add_child(col)

	_gem = Node3D.new()
	add_child(_gem)
	var cone_h := 0.55 * world_size
	var cone_r := 0.3 * world_size
	for i in range(2):
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = cone_r
		cm.height = cone_h
		cm.radial_segments = 6
		cm.rings = 1
		mi.mesh = cm
		var m := _make_mat(tint, 2.5)
		mi.material_override = m
		_mats.append(m)
		mi.position = Vector3(0, cone_h * 0.5, 0)
		if i == 1:
			mi.rotation.x = PI                    # flipped cone = bipyramid
			mi.position = Vector3(0, -cone_h * 0.5, 0)
		_gem.add_child(mi)

	_ring = MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.55 * world_size
	rm.bottom_radius = 0.55 * world_size
	rm.height = 0.03
	rm.radial_segments = 24
	rm.rings = 1
	_ring.mesh = rm
	var rmat := _make_mat(tint, 1.5)
	rmat.albedo_color.a = 0.55
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = rmat
	_mats.append(rmat)
	add_child(_ring)

	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.light_energy = 2.2
	_light.omni_range = 4.0 * world_size
	add_child(_light)

	_base_y = position.y


func _process(delta: float) -> void:
	if _dead:
		return
	_t += delta
	_gem.rotation.y += delta * 1.4
	_gem.position.y = 0.06 * sin(_t * 2.2)
	_ring.rotation.y -= delta * 0.9
	_ring.position.y = -0.25 * world_size
	_flash = maxf(0.0, _flash - delta * 4.0)
	var hp_f := health / maxf(max_health, 0.001)
	var energy := 2.0 + 2.0 * (1.0 - hp_f) + _flash * 5.0     # glows angrier as it weakens
	for m in _mats:
		m.emission_energy_multiplier = energy
	_light.light_energy = 1.6 + _flash * 3.0 + 0.3 * sin(_t * 5.0)


## A shockwave moment - the boss script calls this when the crystal pulses.
func pulse() -> void:
	_flash = 1.0


# ------------------------------------------------------------------ damage API
func take_damage(amount: Variant = 1.0, _a: Variant = null, _b: Variant = null) -> void:
	if _dead:
		return
	var dmg := 1.0
	if typeof(amount) == TYPE_INT or typeof(amount) == TYPE_FLOAT:
		dmg = float(amount)
	if dmg <= 0.0:
		return
	health = maxf(0.0, health - dmg)
	_flash = 1.0
	damaged.emit(health, max_health)
	if health <= 0.0:
		_shatter()


func apply_damage(a: Variant = 1.0, b: Variant = null, c: Variant = null) -> void: take_damage(a, b, c)
func damage(a: Variant = 1.0, b: Variant = null, c: Variant = null) -> void: take_damage(a, b, c)
func hurt(a: Variant = 1.0, b: Variant = null, c: Variant = null) -> void: take_damage(a, b, c)
func hit(a: Variant = 1.0, b: Variant = null, c: Variant = null) -> void: take_damage(a, b, c)
func receive_damage(a: Variant = 1.0, b: Variant = null, c: Variant = null) -> void: take_damage(a, b, c)


## Silent removal (used when Veyl wins the race and reassembles).
func fizzle() -> void:
	if _dead:
		return
	_dead = true
	_fade_out(0.6, 0.6)


func _shatter() -> void:
	_dead = true
	destroyed.emit()
	_fade_out(0.45, 2.2)


func _fade_out(time: float, grow: float) -> void:
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", true)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_gem, "scale", Vector3.ONE * grow, time)
	for m in _mats:
		tw.tween_property(m, "albedo_color:a", 0.0, time)
	tw.tween_property(_light, "light_energy", 0.0, time)
	tw.chain().tween_callback(queue_free)


func _make_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.2
	return m
