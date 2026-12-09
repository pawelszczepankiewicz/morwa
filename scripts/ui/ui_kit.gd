class_name UIKit
extends RefCounted
## Shared look for all UI: pixel font, panel, lists, labels.

const FONT := preload("res://assets/fonts/AlegreyaSans-Medium.ttf")       # text: clear at any size, every Polish letter
const TITLE_FONT := preload("res://assets/fonts/AlegreyaSC-Bold.ttf")      # headings, banners, the logo
const PANEL := preload("res://assets/ui/panel.png")
const C_TEXT := Color("e8e2d0")
const C_DIM := Color("9a937f")
const C_GOLD := Color("f2d16b")
const C_GOOD := Color("9fd36b")
const C_BAD := Color("e05a5a")

static var _theme: Theme


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 13
	t.set_color("font_color", "Label", C_TEXT)
	t.set_color("font_shadow_color", "Label", Color(0.05, 0.04, 0.08, 0.9))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_constant("line_spacing", "Label", 0)
	# item lists
	var sel := StyleBoxFlat.new()
	sel.bg_color = Color(0.35, 0.28, 0.18, 0.9)
	sel.border_color = Color("c9a95c")
	sel.set_border_width_all(1)
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(1, 1, 1, 0.06)
	t.set_stylebox("panel", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", sel)
	t.set_stylebox("selected_focus", "ItemList", sel)
	t.set_stylebox("hovered", "ItemList", hov)
	t.set_stylebox("hovered_selected", "ItemList", sel)
	t.set_stylebox("hovered_selected_focus", "ItemList", sel)
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_color", "ItemList", C_TEXT)
	t.set_color("font_hovered_color", "ItemList", Color.WHITE)
	t.set_color("font_selected_color", "ItemList", C_GOLD)
	t.set_color("font_hovered_selected_color", "ItemList", C_GOLD)
	t.set_constant("v_separation", "ItemList", 1)
	t.set_constant("h_separation", "ItemList", 4)
	t.set_constant("line_separation", "ItemList", 0)
	# thin scrollbars
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color("8a7650")
	grab.content_margin_left = 2; grab.content_margin_right = 2
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.3)
	track.content_margin_left = 2; track.content_margin_right = 2
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(part, "VScrollBar", grab)
	t.set_stylebox("scroll", "VScrollBar", track)
	t.set_stylebox("scroll_focus", "VScrollBar", track)
	_theme = t
	return t


static func panel(parent: Control, rect: Rect2) -> NinePatchRect:
	var p := NinePatchRect.new()
	p.texture = PANEL
	p.patch_margin_left = 8; p.patch_margin_right = 8
	p.patch_margin_top = 8; p.patch_margin_bottom = 8
	p.position = rect.position
	p.size = rect.size
	parent.add_child(p)
	return p


static func label(parent: Control, text: String, rect: Rect2, color: Color = C_TEXT,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = false) -> Label:
	var l := Label.new()
	if wrap:   # before size: otherwise a long text forces the label wider than the rect
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = text
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = align
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


static func item_list(parent: Control, rect: Rect2, icon_px: int = 0) -> ItemList:
	var il := ItemList.new()
	il.position = rect.position
	il.size = rect.size
	il.focus_mode = Control.FOCUS_ALL
	il.allow_search = false            # letters are hotkeys (I, C, L, E), not search
	if icon_px > 0:
		il.fixed_icon_size = Vector2i(icon_px, icon_px)
	il.item_selected.connect(func(_i: int) -> void: Audio.sfx("ui_move", 0.02, -16.0))
	parent.add_child(il)
	return il


static func icon_rect(parent: Control, rect: Rect2) -> TextureRect:
	var r := TextureRect.new()
	r.position = rect.position
	r.size = rect.size
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(r)
	return r


## Shared header line: "Bursztyn: 20".
static func amber_text() -> String:
	return "Bursztyn: %d" % State.count("bursztyn")


## A backdrop over the whole screen behind a window (windows are 480×270 in the middle; the UI root keeps it fitted).
static func cover(parent: Control, color: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = color
	bg.size = parent.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_to_group("ui_cover")
	parent.add_child(bg)
	return bg


# ------------------------------------------------------------ gamepad in menus and windows
## Stick and D-pad = arrow keys, A = E, B = Esc. The windows are written for the keyboard;
## the UI root turns pad presses into these keys for them.
const PAD_DIRS := [[["ui_up", "move_up"], KEY_UP], [["ui_down", "move_down"], KEY_DOWN],
	[["ui_left", "move_left"], KEY_LEFT], [["ui_right", "move_right"], KEY_RIGHT]]
static var _held := {}


## The key a pad event stands for, or 0. A stick held to one side counts once, like one key press.
static func pad_key(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			return KEY_E
		if event.button_index == JOY_BUTTON_B:
			return KEY_ESCAPE
	elif not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return 0
	var key := 0
	for pair: Array in PAD_DIRS:
		var acts: Array = pair[0]
		if not acts.any(func(a: String) -> bool: return event.is_action(a)):
			continue
		var down: bool = acts.any(func(a: String) -> bool: return event.is_action_pressed(a))
		if down and not _held.get(pair[1], false):
			key = pair[1]
		_held[pair[1]] = down
	return key


## Press and release a key as if typed (marked, so the game still knows the pad is in use).
static func press_key(k: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k as Key
		ev.physical_keycode = k as Key
		ev.pressed = down
		ev.set_meta("pad", true)
		Input.parse_input_event(ev)


## Keyboard or pad wording, whichever the player used last.
static func k(keyboard: String, pad: String) -> String:
	return pad if Game.using_pad else keyboard


## A key-help line that switches between the keyboard and the pad wording by itself.
static func hint(parent: Control, keyboard: String, pad: String, rect: Rect2, color: Color = C_DIM,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = false) -> Label:
	var l := label(parent, k(keyboard, pad), rect, color, align, wrap)
	l.set_meta("kb", keyboard)
	l.set_meta("pad", pad)
	l.add_to_group("key_hint")
	return l


## A heading: small capitals in the title face.
static func title(l: Label, size: int = 0) -> Label:
	l.add_theme_font_override("font", TITLE_FONT)
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	return l


## The dark card behind HUD messages and the clock: a coloured edge on one side.
static func card(accent: Color, right_edge: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.08, 0.82)
	sb.border_color = accent
	if right_edge:
		sb.border_width_right = 2
	else:
		sb.border_width_left = 2
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	return sb
