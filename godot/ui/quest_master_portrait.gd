class_name QuestMasterPortrait
extends Control

const COL_BRONZE := Color(0.62, 0.42, 0.18)

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var s := size
	var cx := s.x * 0.5

	var fur_dark := Color(0.19, 0.13, 0.09)
	var fur := Color(0.34, 0.24, 0.16)
	var fur_light := Color(0.49, 0.36, 0.24)
	var fur_highlight := Color(0.63, 0.48, 0.33)

	var skin := Color(0.65, 0.47, 0.35)
	var skin_shadow := Color(0.43, 0.29, 0.23)

	var grey_beard := Color(0.56, 0.58, 0.60)
	var grey_dark := Color(0.34, 0.37, 0.40)
	var grey_light := Color(0.79, 0.81, 0.82)

	var _leather := Color(0.16, 0.105, 0.075)
	var _leather_light := Color(0.36, 0.23, 0.13)

	var glow := 0.15 + 0.04 * sin(_time * 1.5)

	# ----------------------------------------------------
	# BACKGROUND
	# ----------------------------------------------------

	draw_rect(Rect2(Vector2.ZERO, s), Color(0.018, 0.026, 0.045))

	draw_circle(Vector2(cx, s.y * 0.43), s.x * 0.44, Color(0.16, 0.25, 0.36, glow + 0.12))

	draw_arc(Vector2(cx, s.y * 0.42), s.x * 0.43, 0.0, TAU, 64, Color(0.45, 0.32, 0.17, 0.35), 2.0)

	# ----------------------------------------------------
	# CLOAK AND SHOULDERS
	# ----------------------------------------------------

	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.02, s.y),
				Vector2(s.x * 0.08, s.y * 0.76),
				Vector2(s.x * 0.26, s.y * 0.68),
				Vector2(s.x * 0.74, s.y * 0.68),
				Vector2(s.x * 0.92, s.y * 0.76),
				Vector2(s.x * 0.98, s.y)
			]
		),
		Color(0.12, 0.13, 0.15)
	)

	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.08, s.y * 0.84),
				Vector2(s.x * 0.28, s.y * 0.70),
				Vector2(s.x * 0.40, s.y * 0.79),
				Vector2(s.x * 0.29, s.y),
				Vector2(s.x * 0.04, s.y)
			]
		),
		Color(0.22, 0.20, 0.17)
	)

	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.92, s.y * 0.84),
				Vector2(s.x * 0.72, s.y * 0.70),
				Vector2(s.x * 0.60, s.y * 0.79),
				Vector2(s.x * 0.71, s.y),
				Vector2(s.x * 0.96, s.y)
			]
		),
		Color(0.22, 0.20, 0.17)
	)

	# Neck
	draw_rect(Rect2(s.x * 0.40, s.y * 0.56, s.x * 0.20, s.y * 0.18), skin_shadow)

	# ----------------------------------------------------
	# BEAR HELMET - EARS AND OUTER SHAPE
	# ----------------------------------------------------

	# Ears behind the helmet
	draw_circle(Vector2(s.x * 0.20, s.y * 0.13), s.x * 0.145, fur_dark)

	draw_circle(Vector2(s.x * 0.80, s.y * 0.13), s.x * 0.145, fur_dark)

	draw_circle(Vector2(s.x * 0.20, s.y * 0.13), s.x * 0.087, fur_light)

	draw_circle(Vector2(s.x * 0.80, s.y * 0.13), s.x * 0.087, fur_light)

	draw_circle(Vector2(s.x * 0.20, s.y * 0.13), s.x * 0.045, fur_dark)

	draw_circle(Vector2(s.x * 0.80, s.y * 0.13), s.x * 0.045, fur_dark)

	# Main bear head silhouette
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.13, s.y * 0.31),
				Vector2(s.x * 0.16, s.y * 0.16),
				Vector2(s.x * 0.29, s.y * 0.07),
				Vector2(s.x * 0.50, s.y * 0.035),
				Vector2(s.x * 0.71, s.y * 0.07),
				Vector2(s.x * 0.84, s.y * 0.16),
				Vector2(s.x * 0.87, s.y * 0.31),
				Vector2(s.x * 0.78, s.y * 0.40),
				Vector2(s.x * 0.22, s.y * 0.40)
			]
		),
		fur_dark
	)

	# Fur face
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.19, s.y * 0.28),
				Vector2(s.x * 0.25, s.y * 0.15),
				Vector2(s.x * 0.39, s.y * 0.10),
				Vector2(s.x * 0.50, s.y * 0.085),
				Vector2(s.x * 0.61, s.y * 0.10),
				Vector2(s.x * 0.75, s.y * 0.15),
				Vector2(s.x * 0.81, s.y * 0.28),
				Vector2(s.x * 0.73, s.y * 0.36),
				Vector2(s.x * 0.27, s.y * 0.36)
			]
		),
		fur
	)

	# Fur forehead highlights
	draw_line(Vector2(s.x * 0.31, s.y * 0.16), Vector2(s.x * 0.43, s.y * 0.12), fur_highlight, 2.0)

	draw_line(Vector2(s.x * 0.57, s.y * 0.12), Vector2(s.x * 0.69, s.y * 0.16), fur_highlight, 2.0)

	# Bear muzzle
	draw_circle(Vector2(cx, s.y * 0.275), s.x * 0.135, fur_light)

	draw_circle(Vector2(cx, s.y * 0.255), s.x * 0.052, Color(0.055, 0.04, 0.03))

	# Bear nose highlight
	draw_circle(Vector2(s.x * 0.485, s.y * 0.245), s.x * 0.012, Color(0.35, 0.29, 0.24))

	# Bear mouth
	draw_line(Vector2(cx, s.y * 0.28), Vector2(cx, s.y * 0.315), fur_dark, 2.0)

	draw_line(Vector2(s.x * 0.46, s.y * 0.32), Vector2(cx, s.y * 0.33), fur_dark, 1.5)

	draw_line(Vector2(cx, s.y * 0.33), Vector2(s.x * 0.54, s.y * 0.32), fur_dark, 1.5)

	# Bear's right eye
	draw_circle(Vector2(s.x * 0.635, s.y * 0.19), 5.0, Color(0.035, 0.025, 0.018))

	draw_circle(Vector2(s.x * 0.635, s.y * 0.19), 2.0, Color(0.75, 0.61, 0.39))

	# Bear's left eye - pale, cloudy, and visibly damaged
	draw_circle(Vector2(s.x * 0.365, s.y * 0.19), 7.0, Color(0.95, 0.95, 0.88))

	draw_circle(Vector2(s.x * 0.365, s.y * 0.19), 4.0, Color(0.82, 0.84, 0.81))

	# Red scar - crosses directly through the white eyeball
	draw_line(
		Vector2(s.x * 0.285, s.y * 0.105),
		Vector2(s.x * 0.435, s.y * 0.285),
		Color(0.20, 0.035, 0.035),
		7.0
	)

	draw_line(
		Vector2(s.x * 0.285, s.y * 0.105),
		Vector2(s.x * 0.435, s.y * 0.285),
		Color(0.72, 0.12, 0.12),
		3.5
	)

	# Small scar branches
	draw_line(
		Vector2(s.x * 0.34, s.y * 0.17),
		Vector2(s.x * 0.29, s.y * 0.18),
		Color(0.65, 0.10, 0.10),
		2.0
	)

	draw_line(
		Vector2(s.x * 0.39, s.y * 0.235),
		Vector2(s.x * 0.44, s.y * 0.22),
		Color(0.65, 0.10, 0.10),
		2.0
	)

	# ----------------------------------------------------
	# HUMAN HEAD - MOSTLY BALD UNDER THE BEAR HELMET
	# ----------------------------------------------------

	# Face shape
	draw_circle(Vector2(cx, s.y * 0.485), s.x * 0.205, skin)

	# Bald scalp visible beneath helmet
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.315, s.y * 0.335),
				Vector2(s.x * 0.37, s.y * 0.305),
				Vector2(s.x * 0.50, s.y * 0.30),
				Vector2(s.x * 0.63, s.y * 0.305),
				Vector2(s.x * 0.685, s.y * 0.335),
				Vector2(s.x * 0.66, s.y * 0.405),
				Vector2(s.x * 0.34, s.y * 0.405)
			]
		),
		skin
	)

	# Soft forehead shading
	draw_line(
		Vector2(s.x * 0.37, s.y * 0.38),
		Vector2(s.x * 0.63, s.y * 0.38),
		Color(0.78, 0.60, 0.47, 0.55),
		2.0
	)

	# Bald head shine
	draw_arc(
		Vector2(cx, s.y * 0.35),
		s.x * 0.105,
		PI * 1.12,
		PI * 1.88,
		24,
		Color(0.88, 0.69, 0.54, 0.55),
		2.0
	)

	# Human face shadow
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.31, s.y * 0.48),
				Vector2(s.x * 0.69, s.y * 0.48),
				Vector2(s.x * 0.64, s.y * 0.62),
				Vector2(s.x * 0.50, s.y * 0.67),
				Vector2(s.x * 0.36, s.y * 0.62)
			]
		),
		Color(0.36, 0.24, 0.20, 0.38)
	)

	# Grey hair only at the temples
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.30, s.y * 0.37),
				Vector2(s.x * 0.25, s.y * 0.43),
				Vector2(s.x * 0.26, s.y * 0.57),
				Vector2(s.x * 0.32, s.y * 0.64),
				Vector2(s.x * 0.36, s.y * 0.53),
				Vector2(s.x * 0.35, s.y * 0.40)
			]
		),
		grey_beard
	)

	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.70, s.y * 0.37),
				Vector2(s.x * 0.75, s.y * 0.43),
				Vector2(s.x * 0.74, s.y * 0.57),
				Vector2(s.x * 0.68, s.y * 0.64),
				Vector2(s.x * 0.64, s.y * 0.53),
				Vector2(s.x * 0.65, s.y * 0.40)
			]
		),
		grey_beard
	)

	# Temple hair strands
	for i in range(4):
		var left_x := s.x * (0.275 + float(i) * 0.018)
		var right_x := s.x * (0.725 - float(i) * 0.018)

		draw_line(Vector2(left_x, s.y * 0.42), Vector2(left_x + 2.0, s.y * 0.59), grey_light, 1.5)

		draw_line(Vector2(right_x, s.y * 0.42), Vector2(right_x - 2.0, s.y * 0.59), grey_light, 1.5)

	# ----------------------------------------------------
	# HUMAN FACE DETAILS
	# ----------------------------------------------------

	# Heavy eyebrows
	draw_line(
		Vector2(s.x * 0.35, s.y * 0.445),
		Vector2(s.x * 0.46, s.y * 0.43),
		Color(0.38, 0.34, 0.30),
		3.5
	)

	draw_line(
		Vector2(s.x * 0.54, s.y * 0.43),
		Vector2(s.x * 0.65, s.y * 0.445),
		Color(0.38, 0.34, 0.30),
		3.5
	)

	# Human eyes
	draw_line(
		Vector2(s.x * 0.37, s.y * 0.47),
		Vector2(s.x * 0.45, s.y * 0.47),
		Color(0.12, 0.08, 0.06),
		2.0
	)

	draw_line(
		Vector2(s.x * 0.55, s.y * 0.47),
		Vector2(s.x * 0.63, s.y * 0.47),
		Color(0.12, 0.08, 0.06),
		2.0
	)

	draw_circle(Vector2(s.x * 0.41, s.y * 0.47), 2.0, Color(0.08, 0.06, 0.05))

	draw_circle(Vector2(s.x * 0.59, s.y * 0.47), 2.0, Color(0.08, 0.06, 0.05))

	# Nose
	draw_line(Vector2(cx, s.y * 0.46), Vector2(cx - 3.0, s.y * 0.535), skin_shadow, 2.5)

	draw_line(Vector2(cx - 3.0, s.y * 0.535), Vector2(cx + 3.0, s.y * 0.535), skin_shadow, 2.0)

	# ----------------------------------------------------
	# CONNECTED GREY MUSTACHE AND BEARD
	# ----------------------------------------------------

	# Main full beard
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.30, s.y * 0.535),
				Vector2(s.x * 0.35, s.y * 0.56),
				Vector2(s.x * 0.42, s.y * 0.585),
				Vector2(s.x * 0.50, s.y * 0.60),
				Vector2(s.x * 0.58, s.y * 0.585),
				Vector2(s.x * 0.65, s.y * 0.56),
				Vector2(s.x * 0.70, s.y * 0.535),
				Vector2(s.x * 0.68, s.y * 0.69),
				Vector2(s.x * 0.62, s.y * 0.79),
				Vector2(s.x * 0.56, s.y * 0.86),
				Vector2(s.x * 0.50, s.y * 0.91),
				Vector2(s.x * 0.44, s.y * 0.86),
				Vector2(s.x * 0.38, s.y * 0.79),
				Vector2(s.x * 0.32, s.y * 0.69)
			]
		),
		grey_beard
	)

	# Darker beard underside
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.37, s.y * 0.62),
				Vector2(s.x * 0.63, s.y * 0.62),
				Vector2(s.x * 0.60, s.y * 0.77),
				Vector2(s.x * 0.50, s.y * 0.87),
				Vector2(s.x * 0.40, s.y * 0.77)
			]
		),
		grey_dark
	)

	# Beard side volume
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.31, s.y * 0.55),
				Vector2(s.x * 0.39, s.y * 0.60),
				Vector2(s.x * 0.41, s.y * 0.73),
				Vector2(s.x * 0.36, s.y * 0.70)
			]
		),
		Color(0.46, 0.49, 0.52)
	)

	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.69, s.y * 0.55),
				Vector2(s.x * 0.61, s.y * 0.60),
				Vector2(s.x * 0.59, s.y * 0.73),
				Vector2(s.x * 0.64, s.y * 0.70)
			]
		),
		Color(0.46, 0.49, 0.52)
	)

	# Mustache - two thick connected curls
	draw_line(Vector2(s.x * 0.50, s.y * 0.565), Vector2(s.x * 0.44, s.y * 0.545), grey_dark, 8.0)

	draw_line(Vector2(s.x * 0.44, s.y * 0.545), Vector2(s.x * 0.38, s.y * 0.555), grey_beard, 7.0)

	draw_line(Vector2(s.x * 0.50, s.y * 0.565), Vector2(s.x * 0.56, s.y * 0.545), grey_dark, 8.0)

	draw_line(Vector2(s.x * 0.56, s.y * 0.545), Vector2(s.x * 0.62, s.y * 0.555), grey_beard, 7.0)

	# Mustache highlights
	draw_line(Vector2(s.x * 0.40, s.y * 0.548), Vector2(s.x * 0.46, s.y * 0.558), grey_light, 1.5)

	draw_line(Vector2(s.x * 0.60, s.y * 0.548), Vector2(s.x * 0.54, s.y * 0.558), grey_light, 1.5)

	# Individual beard strands
	for i in range(9):
		var x := s.x * (0.34 + float(i) * 0.04)

		draw_line(
			Vector2(x, s.y * 0.62),
			Vector2(x + sin(float(i) * 0.8) * 3.0, s.y * (0.77 + float(i % 3) * 0.025)),
			grey_light if i % 2 == 0 else grey_beard,
			1.5
		)

	# ----------------------------------------------------
	# BEER MUG - HELD BESIDE HIS BEARD
	# ----------------------------------------------------

	# Arm and hand behind the mug
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.76, s.y * 0.72),
				Vector2(s.x * 0.83, s.y * 0.66),
				Vector2(s.x * 0.91, s.y * 0.70),
				Vector2(s.x * 0.93, s.y * 0.83),
				Vector2(s.x * 0.84, s.y * 0.87)
			]
		),
		skin
	)

	# Mug handle
	draw_arc(
		Vector2(s.x * 0.82, s.y * 0.675),
		s.x * 0.105,
		-PI * 0.42,
		PI * 0.42,
		24,
		Color(0.68, 0.43, 0.19),
		7.0
	)

	draw_arc(
		Vector2(s.x * 0.82, s.y * 0.675),
		s.x * 0.065,
		-PI * 0.42,
		PI * 0.42,
		24,
		Color(0.10, 0.07, 0.045),
		3.0
	)

	# Mug body
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.70, s.y * 0.59),
				Vector2(s.x * 0.88, s.y * 0.59),
				Vector2(s.x * 0.86, s.y * 0.78),
				Vector2(s.x * 0.83, s.y * 0.81),
				Vector2(s.x * 0.75, s.y * 0.81),
				Vector2(s.x * 0.72, s.y * 0.78)
			]
		),
		Color(0.65, 0.36, 0.12)
	)

	# Mug shadow
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(s.x * 0.81, s.y * 0.60),
				Vector2(s.x * 0.88, s.y * 0.60),
				Vector2(s.x * 0.86, s.y * 0.77),
				Vector2(s.x * 0.82, s.y * 0.79)
			]
		),
		Color(0.36, 0.18, 0.07)
	)

	# Golden beer
	draw_rect(Rect2(s.x * 0.725, s.y * 0.625, s.x * 0.135, s.y * 0.145), Color(0.91, 0.60, 0.12))

	# Beer highlights
	draw_line(
		Vector2(s.x * 0.75, s.y * 0.64),
		Vector2(s.x * 0.75, s.y * 0.75),
		Color(1.0, 0.82, 0.35),
		3.0
	)

	# Foam top
	draw_rect(Rect2(s.x * 0.715, s.y * 0.575, s.x * 0.155, s.y * 0.045), Color(0.96, 0.91, 0.76))

	draw_circle(Vector2(s.x * 0.745, s.y * 0.575), s.x * 0.035, Color(0.98, 0.94, 0.82))

	draw_circle(Vector2(s.x * 0.80, s.y * 0.565), s.x * 0.04, Color(0.98, 0.94, 0.82))

	draw_circle(Vector2(s.x * 0.85, s.y * 0.58), s.x * 0.03, Color(0.98, 0.94, 0.82))

	# Mug rim and base
	draw_line(
		Vector2(s.x * 0.71, s.y * 0.615),
		Vector2(s.x * 0.88, s.y * 0.615),
		Color(0.91, 0.75, 0.48),
		3.0
	)

	draw_line(
		Vector2(s.x * 0.74, s.y * 0.80),
		Vector2(s.x * 0.85, s.y * 0.80),
		Color(0.91, 0.75, 0.48),
		3.0
	)

	# Hand around the mug
	draw_circle(Vector2(s.x * 0.71, s.y * 0.72), s.x * 0.045, skin)

	draw_line(
		Vector2(s.x * 0.69, s.y * 0.70),
		Vector2(s.x * 0.73, s.y * 0.74),
		Color(0.82, 0.60, 0.45),
		2.0
	)

	# ----------------------------------------------------
	# CLOAK DETAILS AND FINAL ACCENTS
	# ----------------------------------------------------

	# Bronze cloak clasp
	draw_circle(Vector2(cx, s.y * 0.94), 9.0, COL_BRONZE)

	draw_circle(Vector2(cx, s.y * 0.94), 5.0, Color(0.045, 0.055, 0.075))

	draw_circle(Vector2(cx, s.y * 0.94), 2.5, Color(0.45, 0.78, 1.0, 0.6 + 0.3 * sin(_time * 2.0)))
