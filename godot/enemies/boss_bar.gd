extends CanvasLayer
## Boss bar for Ossuarch Veyl. Created and driven by skeleton_mage.gd - no scene needed.
##
##   WARD bar         thin cyan bar above the health bar (the Soul Ward)
##   HEALTH bar       big bar with a pale "damage trail" and phase notches
##   REASSEMBLY bar   appears only while the boss is a pile of bones, with a
##                    second bar for the Soul Phylactery players must smash
##   BANNERS          big centred text for phase changes / resurrection

const COL_PANEL := Color(0.04, 0.05, 0.08, 0.93)
const COL_BRONZE := Color(0.62, 0.42, 0.18)
const COL_BRONZE_DIM := Color(0.36, 0.25, 0.12)
const COL_TEXT := Color(0.86, 0.9, 0.96)
const COL_MUTED := Color(0.55, 0.62, 0.7)
const COL_WARD := Color(0.4, 0.8, 1.0)
const COL_HP := Color(0.9, 0.34, 0.14)
const COL_TRAIL := Color(0.95, 0.86, 0.7, 0.95)
const COL_REASM := Color(0.78, 0.92, 1.0)
const COL_PHYL := Color(1.0, 0.62, 0.2)
const COL_VULN := Color(1.0, 0.85, 0.35)

@export var trail_speed := 0.35   ## how fast the pale damage trail catches up (fraction / second)

var _root: Control
var _frame: PanelContainer
var _name_label: Label
var _epithet_label: Label
var _phase_label: Label
var _lives_label: Label
var _ward_bar: ProgressBar
var _ward_label: Label
var _hp_holder: Control
var _hp_bar: ProgressBar
var _trail_bar: ProgressBar
var _hp_fill: StyleBoxFlat
var _ward_fill: StyleBoxFlat
var _notch_layer: Control
var _notches: Array = []
var _reasm_box: VBoxContainer
var _reasm_bar: ProgressBar
var _reasm_label: Label
var _phyl_bar: ProgressBar
var _phyl_label: Label
var _banner: Label
var _banner_tween: Tween
var _vulnerable := false
var _pulse := 0.0
var _accent := COL_HP


func _ready() -> void:
	layer = 20
	_build()
	_root.modulate.a = 0.0
	visible = false


# ------------------------------------------------------------------ public API
func setup(boss_name: String, epithet: String, lives_total: int) -> void:
	_name_label.text = boss_name
	_epithet_label.text = epithet
	set_lives(lives_total, lives_total)
	set_phase(1, 3)
	set_reassembly(false)


func show_bar() -> void:
	visible = true
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.8)


func hide_bar(fade: bool = true) -> void:
	if not fade:
		_root.modulate.a = 0.0
		visible = false
		return
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 1.0)
	tw.tween_callback(func(): visible = false)


func set_health(current: float, maximum: float) -> void:
	var f := clampf(current / maxf(maximum, 0.001), 0.0, 1.0)
	_hp_bar.value = f
	if _trail_bar.value < f:      # healed / revived: snap the trail up
		_trail_bar.value = f


func set_ward(current: float, maximum: float) -> void:
	var f := clampf(current / maxf(maximum, 0.001), 0.0, 1.0)
	_ward_bar.value = f
	_ward_label.visible = f > 0.0 and not _vulnerable


func set_phase(phase: int, total: int) -> void:
	var s := ""
	for i in range(1, total + 1):
		s += "◆ " if i <= phase else "◇ "
	_phase_label.text = s.strip_edges()


func set_lives(left: int, total: int) -> void:
	var s := ""
	for i in range(total):
		s += "☠ " if i < left else "· "
	_lives_label.text = s.strip_edges()


func set_aspect(color: Color) -> void:
	_accent = color
	_hp_fill.bg_color = color
	_name_label.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.35))


func set_notches(fractions: Array) -> void:
	_notches = fractions
	_layout_notches()


func set_vulnerable(on: bool) -> void:
	_vulnerable = on
	_ward_label.text = "SHATTERED" if on else "SOUL WARD"
	_ward_label.visible = on
	_ward_fill.bg_color = COL_VULN if on else COL_WARD


func set_reassembly(active: bool, progress: float = 0.0, seconds_left: float = 0.0) -> void:
	_reasm_box.visible = active
	if not active:
		return
	_reasm_bar.value = clampf(progress, 0.0, 1.0)
	_reasm_label.text = "REASSEMBLING  %0.0fs" % ceilf(seconds_left)


func set_phylactery(current: float, maximum: float) -> void:
	_phyl_bar.value = clampf(current / maxf(maximum, 0.001), 0.0, 1.0)


func banner(text: String, color: Color = Color(1, 0.9, 0.75), seconds: float = 2.6) -> void:
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.modulate.a = 0.0
	_banner.scale = Vector2(1.12, 1.12)
	_banner_tween = create_tween().set_parallel(true)
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.3)
	_banner_tween.tween_property(_banner, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.chain().tween_interval(maxf(seconds - 0.9, 0.1))
	_banner_tween.chain().tween_property(_banner, "modulate:a", 0.0, 0.6)


# ------------------------------------------------------------------ per-frame
func _process(delta: float) -> void:
	if _trail_bar.value > _hp_bar.value:
		_trail_bar.value = maxf(_hp_bar.value, _trail_bar.value - trail_speed * delta)
	_pulse += delta
	if _vulnerable:                                    # shattered ward: gold bar flashes
		var k := 0.5 + 0.5 * sin(_pulse * 10.0)
		_ward_bar.value = 1.0
		_ward_fill.bg_color = COL_VULN.lerp(Color.WHITE, k * 0.4)


# ------------------------------------------------------------------ construction
func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_frame = PanelContainer.new()
	_frame.anchor_left = 0.2
	_frame.anchor_right = 0.8
	_frame.anchor_top = 0.0
	_frame.anchor_bottom = 0.0
	_frame.offset_top = 14.0
	_frame.offset_bottom = 24.0
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_theme_stylebox_override("panel", _box(COL_PANEL, COL_BRONZE, 2, 6, 12))
	_root.add_child(_frame)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	_frame.add_child(vb)

	# title row:  phase pips | NAME / epithet | lives
	var top := HBoxContainer.new()
	vb.add_child(top)
	_phase_label = _label("", 16, COL_MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	_phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_phase_label)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	top.add_child(mid)
	_name_label = _label("", 26, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	mid.add_child(_name_label)
	_epithet_label = _label("", 14, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	mid.add_child(_epithet_label)
	_lives_label = _label("", 16, COL_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_lives_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_lives_label)

	# ward bar (thin) with its label floating on top
	var ward_holder := Control.new()
	ward_holder.custom_minimum_size = Vector2(0, 12)
	vb.add_child(ward_holder)
	var w := _make_bar(COL_WARD)
	_ward_bar = w[0]
	_ward_fill = w[1]
	_ward_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	ward_holder.add_child(_ward_bar)
	_ward_label = _label("SOUL WARD", 10, Color(0.02, 0.05, 0.08), HORIZONTAL_ALIGNMENT_CENTER)
	_ward_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ward_label.visible = false
	ward_holder.add_child(_ward_label)

	# health bar = pale trail underneath + coloured fill on top + notches
	_hp_holder = Control.new()
	_hp_holder.custom_minimum_size = Vector2(0, 24)
	vb.add_child(_hp_holder)
	var t := _make_bar(COL_TRAIL)
	_trail_bar = t[0]
	_trail_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_holder.add_child(_trail_bar)
	var h := _make_bar(COL_HP)
	_hp_bar = h[0]
	_hp_fill = h[1]
	_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_holder.add_child(_hp_bar)
	_notch_layer = Control.new()
	_notch_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_holder.add_child(_notch_layer)
	_hp_holder.resized.connect(_layout_notches)

	# reassembly panel (hidden until the boss falls)
	_reasm_box = VBoxContainer.new()
	_reasm_box.add_theme_constant_override("separation", 3)
	_reasm_box.visible = false
	vb.add_child(_reasm_box)
	_reasm_label = _label("REASSEMBLING", 14, COL_REASM, HORIZONTAL_ALIGNMENT_CENTER)
	_reasm_box.add_child(_reasm_label)
	var r := _make_bar(COL_REASM)
	_reasm_bar = r[0]
	_reasm_bar.custom_minimum_size = Vector2(0, 12)
	_reasm_box.add_child(_reasm_bar)
	_phyl_label = _label("SOUL PHYLACTERY - DESTROY IT!", 13, COL_PHYL, HORIZONTAL_ALIGNMENT_CENTER)
	_reasm_box.add_child(_phyl_label)
	var p := _make_bar(COL_PHYL)
	_phyl_bar = p[0]
	_phyl_bar.custom_minimum_size = Vector2(0, 12)
	_phyl_bar.value = 1.0
	_reasm_box.add_child(_phyl_bar)

	# banner
	_banner = _label("", 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.anchor_left = 0.0
	_banner.anchor_right = 1.0
	_banner.anchor_top = 0.3
	_banner.anchor_bottom = 0.3
	_banner.offset_bottom = 130.0
	_banner.pivot_offset = Vector2(0, 0)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_banner.add_theme_constant_override("shadow_offset_y", 3)
	_banner.add_theme_constant_override("outline_size", 6)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_banner.modulate.a = 0.0
	_root.add_child(_banner)
	_banner.resized.connect(func(): _banner.pivot_offset = _banner.size * 0.5)


func _layout_notches() -> void:
	if _notch_layer == null:
		return
	for c in _notch_layer.get_children():
		c.queue_free()
	for f in _notches:
		var line := ColorRect.new()
		line.color = Color(0.05, 0.05, 0.08, 0.95)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.anchor_left = float(f)
		line.anchor_right = float(f)
		line.anchor_top = 0.0
		line.anchor_bottom = 1.0
		line.offset_left = -1.0
		line.offset_right = 1.0
		_notch_layer.add_child(line)


func _make_bar(fill_col: Color) -> Array:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0001
	bar.value = 1.0
	bar.add_theme_stylebox_override("background", _box(Color(0.03, 0.04, 0.06, 0.95), COL_BRONZE_DIM, 2, 3, 0))
	var fill := _box(fill_col, Color(0, 0, 0, 0), 0, 2, 0)
	bar.add_theme_stylebox_override("fill", fill)
	return [bar, fill]


func _label(text: String, size: int, color: Color, align: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align as HorizontalAlignment
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(bg: Color, border: Color, border_w: int, radius: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	return s
