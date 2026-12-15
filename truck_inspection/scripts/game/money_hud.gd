## Phase D: the player's money, always on screen while driving (top centre, under the clock, clear
## of the driving controls). It shows the balance of the saved game's Economy, read again every
## frame (a purchase, a load or a new game shows at once); it never shows a number of its own.
class_name MoneyHud
extends PanelContainer

const TOP := 40.0 ## below the clock (WorldHud, 4..34)
const FONT := 20

var state: GameState
var label: Label
var shown := -1 ## the balance on screen (-1 = none yet)


func setup(p_state: GameState) -> void:
	state = p_state
	name = "MoneyHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS # also while the game is paused (workshop, menus)
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = TOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.5)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	add_theme_stylebox_override("panel", sb)
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_font_size_override("font_size", FONT)
	label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	refresh()


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	if state == null or label == null:
		return
	var b := state.economy.balance
	if b != shown:
		shown = b
		label.text = MoneyHud.money(b)
		reset_size()
		offset_left = -size.x * 0.5
		offset_right = size.x * 0.5


## "$ 50 000" (a space between thousands, the same in both languages).
static func money(v: int) -> String:
	var neg := v < 0
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("−$ " if neg else "$ ") + s + out
