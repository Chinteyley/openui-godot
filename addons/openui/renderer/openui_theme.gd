class_name OpenUITheme
extends RefCounted

const BG_PANEL := Color(0.055, 0.075, 0.118, 0.92)
const BG_ELEVATED := Color(0.082, 0.114, 0.176, 0.96)
const BG_INPUT := Color(0.043, 0.059, 0.094, 0.98)
const BORDER_SUBTLE := Color(0.22, 0.34, 0.50, 0.32)
const BORDER_ACCENT := Color(0.22, 0.74, 0.97, 0.65)

const TEXT_PRIMARY := Color(0.95, 0.97, 1.0, 1.0)
const TEXT_MUTED := Color(0.60, 0.69, 0.80, 1.0)
const TEXT_DIM := Color(0.42, 0.50, 0.62, 1.0)

const ACCENT_CYAN := Color(0.22, 0.74, 0.97, 1.0)
const ACCENT_EMERALD := Color(0.06, 0.73, 0.51, 1.0)
const ACCENT_AMBER := Color(0.96, 0.62, 0.04, 1.0)
const ACCENT_CRIMSON := Color(0.94, 0.27, 0.27, 1.0)
const ACCENT_VIOLET := Color(0.55, 0.36, 0.96, 1.0)

static func semantic_color(name: String) -> Color:
	match name.to_lower():
		"green", "emerald", "success", "positive", "ok":
			return ACCENT_EMERALD
		"red", "crimson", "danger", "error", "critical", "negative":
			return ACCENT_CRIMSON
		"amber", "yellow", "warning", "warn", "orange":
			return ACCENT_AMBER
		"violet", "purple":
			return ACCENT_VIOLET
		"cyan", "blue", "info", "primary":
			return ACCENT_CYAN
		_:
			return Color(0.55, 0.63, 0.74, 1.0)

static func make_box(
	bg: Color,
	border: Color = BORDER_SUBTLE,
	radius: int = 10,
	pad_x: int = 14,
	pad_y: int = 12,
	border_w: int = 1
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

static func style_button(btn: Button, variant: String = "secondary") -> void:
	var base_bg := BG_ELEVATED
	var hover_bg := Color(0.12, 0.17, 0.26, 1.0)
	var border := BORDER_SUBTLE
	var txt := TEXT_PRIMARY

	match variant.to_lower():
		"primary":
			base_bg = Color(0.08, 0.45, 0.68, 0.95)
			hover_bg = Color(0.12, 0.56, 0.82, 1.0)
			border = ACCENT_CYAN
		"danger", "destructive":
			base_bg = Color(0.58, 0.14, 0.16, 0.95)
			hover_bg = Color(0.74, 0.18, 0.20, 1.0)
			border = ACCENT_CRIMSON
		"success":
			base_bg = Color(0.05, 0.46, 0.34, 0.95)
			hover_bg = Color(0.07, 0.58, 0.42, 1.0)
			border = ACCENT_EMERALD
		"ghost":
			base_bg = Color(0.0, 0.0, 0.0, 0.0)
			hover_bg = Color(0.15, 0.22, 0.33, 0.55)
			border = Color(0.25, 0.35, 0.48, 0.25)

	btn.add_theme_stylebox_override("normal", make_box(base_bg, border, 8, 14, 8, 1))
	btn.add_theme_stylebox_override("hover", make_box(hover_bg, border.lightened(0.2), 8, 14, 8, 1))
	btn.add_theme_stylebox_override("pressed", make_box(base_bg.darkened(0.15), border, 8, 14, 8, 1))
	btn.add_theme_stylebox_override("focus", make_box(hover_bg, ACCENT_CYAN, 8, 14, 8, 2))
	btn.add_theme_color_override("font_color", txt)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", 13)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
