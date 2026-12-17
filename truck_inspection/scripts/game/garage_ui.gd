## Phase D: the workshop (garage) screen. Opened from the pause menu (world scene, with a saved
## game); the game stays paused while it is open and the driving screen comes back when it closes.
##
## Left: the categories. Centre: the truck in 3D (GaragePreview, a truck of its own: the driving
## truck does not change while the player tries parts). Right: the parts of the category, from the
## catalogue only (TruckCatalog), with price, specs, owned / installed state and compatibility.
## Bottom: balance, the price of the changes, the balance after, EXIT and BUY.
##
## Every change is tried on a PurchaseOrder (preview copy of the truck's setup). BUY opens a
## confirmation with each change and its price; CONFIRM charges once (PurchaseOrder.confirm: never
## twice, never without enough money, parts already owned are free), fits the parts to the driving
## truck and saves. EXIT (or Android back) cancels: nothing is charged and nothing changes.
class_name GarageUi
extends Control

signal closed

const ITEM := "garage" ## the pause menu entry
## category id -> [title, slots]
const CATEGORIES := [
	["engines", "ENGINES", ["engine"]],
	["gearboxes", "GEARBOXES", ["gearbox"]],
	["retarder", "RETARDER", ["retarder"]],
	["cab_paint", "CAB PAINT", ["paint_cab", "skin"]],
	["chassis_paint", "CHASSIS PAINT", ["paint_chassis"]],
	["wheels", "WHEELS", ["paint_rims"]],
	["interior", "INTERIOR", ["int_dashboard", "int_seats", "int_trim", "int_wheel", "int_screens", "int_cab_light"]],
	["accessories", "ACCESSORIES", ["roof_front", "roof_center", "roof_beacon", "horns", "bumper_lights",
		"bull_bar", "side_skirts", "marker_lights", "mudflaps", "exhaust_stacks"]],
	["more", "MORE PARTS", ["grille_finish", "lower_grille", "visor", "window_tint", "headlight_tone", "chassis", "cabin"]],
]
## Colours offered for the "any colour" parts (each is a real "#rrggbb" variant of the catalogue).
const PALETTE := ["#f2f2f2", "#111214", "#a9adb2", "#3b3e43", "#b3121a", "#6a1015", "#e2611a",
	"#e8bf1e", "#1f7a33", "#1c3b2a", "#1f50b5", "#15234d"]
const VIEW_BUTTONS := [["three_quarter", "3/4"], ["front", "FRONT"], ["side", "SIDE"], ["rear", "REAR"],
	["top", "TOP"], ["interior", "CAB"]]

const GREEN := Color(0.55, 1.0, 0.6)
const RED := Color(1.0, 0.45, 0.4)
const AMBER := Color(1.0, 0.8, 0.35)
const GREY := Color(0.75, 0.78, 0.82)

var state: GameState
var driving: Node ## driving_main (pause menu, messages); may be null in the tests
var truck_cfg: VehicleConfig
var order: PurchaseOrder
var preview: GaragePreview
var category := "engines"
var visual_slots := PackedStringArray() ## the looks the model can really show
var message := ""

var _balance_lbl: Label
var _total_lbl: Label
var _after_lbl: Label
var _msg_lbl: Label
var _buy_btn: Button
var _list: VBoxContainer
var _scroll: ScrollContainer
var _cat_buttons := {}
var _dialog: PanelContainer
var _dialog_lines: VBoxContainer
var _dialog_confirm: Button
var _dialog_info: Label
var _built := false
var _prev_disable_3d := false


# ------------------------------------------------------------------ texts

const ES := {
	"WORKSHOP": "TALLER", "WORKSHOP…": "TALLER…",
	"ENGINES": "MOTORES", "GEARBOXES": "CAJAS DE CAMBIOS", "RETARDER": "RETARDER",
	"CAB PAINT": "PINTURA DE CABINA", "CHASSIS PAINT": "PINTURA DEL CHASIS", "WHEELS": "RUEDAS",
	"INTERIOR": "INTERIOR", "ACCESSORIES": "ACCESORIOS", "MORE PARTS": "MÁS PIEZAS",
	"FRONT": "FRENTE", "SIDE": "LADO", "REAR": "ATRÁS", "TOP": "ARRIBA", "CAB": "CABINA",
	"EXIT": "SALIR", "BUY AND FIT": "COMPRAR E INSTALAR", "FIT (FREE)": "INSTALAR (GRATIS)",
	"NO CHANGES": "SIN CAMBIOS", "CONFIRM": "CONFIRMAR", "BACK": "VOLVER",
	"CONFIRM PURCHASE": "CONFIRMAR COMPRA", "UNDO CHANGES": "DESHACER CAMBIOS",
	"Balance: %s": "Saldo: %s", "Changes: %s": "Cambios: %s", "After: %s": "Después: %s",
	"Balance now": "Saldo actual", "Total to pay": "Total a pagar", "Balance after the purchase": "Saldo después de la compra",
	"Owned: free": "Ya comprado: gratis", "Free": "Gratis",
	"INSTALLED": "INSTALADO", "SELECTED": "ELEGIDO", "OWNED": "COMPRADO", "STOCK": "DE SERIE",
	"SELECT": "ELEGIR", "REMOVE": "QUITAR", "ORIGINAL": "ORIGINAL", "NONE": "NINGUNO",
	"Not enough money: %s missing": "No alcanza el dinero: faltan %s",
	"Purchase done: %s paid": "Compra hecha: pagaste %s",
	"Parts fitted (already owned, nothing paid)": "Piezas instaladas (ya eran tuyas, no se pagó nada)",
	"Not enough money: nothing was charged and nothing changed": "No alcanza el dinero: no se cobró nada y nada cambió",
	"That combination is not allowed: nothing was charged": "Esa combinación no se permite: no se cobró nada",
	"Changes undone": "Cambios deshechos",
	"Workshop closed: nothing was charged": "Taller cerrado: no se cobró nada",
	"%d hp · %d N·m · %s": "%d CV · %d N·m · %s",
	"inline 6": "6 en línea", "V8": "V8",
	"Fits the %s (max %d N·m)": "Compatible con la %s (máx. %d N·m)",
	"Too much torque for the %s (max %d N·m): choose a stronger gearbox first": "Demasiado par para la %s (máx. %d N·m): elige antes una caja más fuerte",
	"%d gears · %s → %s · max %d N·m": "%d marchas · %s → %s · máx. %d N·m",
	"Retarder built in": "Retarder incluido", "No retarder": "Sin retarder",
	"Ratios: %s": "Relaciones: %s",
	"Fits the %s (%d N·m)": "Compatible con el %s (%d N·m)",
	"Too weak for the %s (%d N·m)": "No aguanta el %s (%d N·m)",
	"Already built into the %s": "Ya viene incluido en la %s",
	"Engine brake: %d N·m": "Freno motor: %d N·m",
	"estimated values": "valores estimados",
	"The only one available: other versions are a future update": "El único disponible: otras versiones son una actualización futura",
	"engine_torque_exceeds_gearbox": "El motor tiene más par del que aguanta la caja: no se permite",
	"retarder_already_built_in": "Esta caja ya trae retarder: no se puede añadir otro",
	"Not compatible": "No compatible",
	"ON": "PUESTO", "OFF": "SIN PONER",
	# catalogue names
	"12-speed direct": "Caja de 12 directa", "12-speed overdrive": "Caja de 12 con sobremarcha",
	"6-speed automatic": "Automática de 6", "16-speed overdrive": "Caja de 16 con sobremarcha",
	"Retarder": "Retarder", "4x2 chassis": "Chasis 4x2", "High cab": "Cabina alta",
	"Cab paint": "Pintura de cabina", "Chassis paint": "Pintura del chasis", "Rim colour": "Color de llantas",
	"Stripes livery": "Franjas", "Flames livery": "Llamas", "Grille finish": "Acabado de la parrilla",
	"Lower grille": "Parrilla inferior", "Sun visor colour": "Color de la visera", "Window tint": "Polarizado de vidrios",
	"Headlight tone": "Tono de los faros", "Roof light bar": "Barra de luces de techo", "Roof spoiler": "Deflector de techo",
	"Beacon light": "Baliza", "Air horns": "Bocinas de aire", "Auxiliary spot lights": "Faros auxiliares",
	"Front bull bar": "Defensa delantera", "Side skirts": "Faldones laterales", "LED marker lights": "Luces de gálibo LED",
	"Mudflaps": "Faldillas", "Vertical exhaust stacks": "Escapes verticales", "Dashboard colour": "Color del tablero",
	"Seats": "Asientos", "Door and roof trim colour": "Color de puertas y techo", "Steering wheel": "Volante",
	"Screen backlight": "Luz de las pantallas", "Cab light": "Luz de la cabina", "V8 750 Open Exhaust": "V8 750 escape libre",
	# variants
	"red": "rojo", "blue": "azul", "black": "negro", "white": "blanco", "orange": "naranja", "green": "verde",
	"chrome": "cromo", "body": "color cabina", "light": "claro", "dark": "oscuro", "cool": "frío", "warm": "cálido",
	"black_leather": "cuero negro", "brown_leather": "cuero marrón", "red_leather": "cuero rojo",
	"grey_fabric": "tela gris", "blue_fabric": "tela azul", "wood": "madera", "original": "original",
}
static var _texts_added := false


static func register_texts() -> void:
	if _texts_added:
		return
	var t := Translation.new()
	t.locale = "es_419"
	for k: String in ES:
		t.add_message(k, ES[k])
	TranslationServer.add_translation(t)
	_texts_added = true


static func t(s: String) -> String:
	return I18n.t(s)


# ------------------------------------------------------------------ open / close

## Opens the workshop. cfg: the driving truck's config (the preview truck is built like it).
func open(p_state: GameState, p_driving: Node, cfg: VehicleConfig) -> void:
	register_texts()
	state = p_state
	driving = p_driving
	truck_cfg = cfg
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _built:
		_build()
	order = state.new_order()
	preview = GaragePreview.new()
	_preview_box.add_child(preview)
	_preview_box.move_child(preview, 0)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.setup(cfg)
	visual_slots = TruckLooks.visual_slots(preview.model)
	# a category with nothing this model can show is not offered (its button hidden)
	for k: String in _cat_buttons:
		(_cat_buttons[k] as Button).visible = k in category_ids()
	if category not in category_ids():
		category = category_ids()[0]
	preview.show_setup(order.preview)
	message = ""
	_dialog.hide()
	show()
	# the world behind is not drawn while the workshop covers it (the game is paused anyway)
	_prev_disable_3d = get_viewport().disable_3d
	get_viewport().disable_3d = true
	select_category(category)
	_refresh_money()


## Closes without buying (cancel): nothing charged, the driving truck as it was.
func exit() -> void:
	if not visible:
		return
	if order and not order.closed:
		order.cancel()
	_close()
	message = "Workshop closed: nothing was charged"
	if driving and driving.has_method("flash"):
		driving.call("flash", t(message))


func _close() -> void:
	_dialog.hide()
	hide()
	get_viewport().disable_3d = _prev_disable_3d
	if preview:
		preview.queue_free()
		preview = null
	closed.emit()


func is_open() -> bool:
	return visible


# ------------------------------------------------------------------ building the screen

var _preview_box: Control


func _build() -> void:
	_built = true
	name = "GarageUi"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := MarginContainer.new()
	root.name = "Margins"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_safe_margins(root)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	root.add_child(col)
	# --- top bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	col.add_child(top)
	var title := _label("WORKSHOP", 26, Color.WHITE)
	top.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_balance_lbl = _label("", 24, GREEN, false)
	_balance_lbl.name = "Balance"
	top.add_child(_balance_lbl)
	# --- middle: categories | preview | parts
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 10)
	col.add_child(mid)
	var cats_scroll := ScrollContainer.new()
	cats_scroll.custom_minimum_size = Vector2(212, 0)
	cats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(cats_scroll)
	var cats := VBoxContainer.new()
	cats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cats.add_theme_constant_override("separation", 6)
	cats_scroll.add_child(cats)
	for c: Array in CATEGORIES:
		var b := _button(c[1], 18, Vector2(200, 54))
		b.name = "Cat_" + c[0]
		b.toggle_mode = true
		var cid: String = c[0]
		b.pressed.connect(func() -> void: select_category(cid))
		cats.add_child(b)
		_cat_buttons[cid] = b
	_preview_box = Control.new()
	_preview_box.name = "PreviewBox"
	_preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_box.size_flags_stretch_ratio = 1.0
	_preview_box.clip_contents = true
	mid.add_child(_preview_box)
	var views := HBoxContainer.new()
	views.name = "Views"
	views.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	views.offset_top = -60
	views.offset_bottom = -6
	views.offset_left = 6
	views.offset_right = -6
	views.alignment = BoxContainer.ALIGNMENT_CENTER
	views.add_theme_constant_override("separation", 4)
	_preview_box.add_child(views)
	for v: Array in VIEW_BUTTONS:
		var b := _button(v[1], 15, Vector2(66, 50))
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		var vid: String = v[0]
		b.pressed.connect(func() -> void: if preview: preview.set_view(vid))
		views.add_child(b)
	for z: Array in [["−", 1.15], ["+", 0.87]]:
		var b := _button(z[0], 22, Vector2(52, 50))
		var f: float = z[1]
		b.pressed.connect(func() -> void: if preview: preview.zoom(f))
		views.add_child(b)
	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(430, 0)
	right.add_theme_stylebox_override("panel", _box(Color(0.12, 0.13, 0.16), 8))
	mid.add_child(right)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "Parts"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	# --- bottom bar
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	bottom.custom_minimum_size = Vector2(0, 66)
	col.add_child(bottom)
	var exit_btn := _button("EXIT", 20, Vector2(150, 62))
	exit_btn.name = "Exit"
	exit_btn.pressed.connect(exit)
	bottom.add_child(exit_btn)
	var undo := _button("UNDO CHANGES", 16, Vector2(150, 62))
	undo.name = "Undo"
	undo.pressed.connect(undo_changes)
	bottom.add_child(undo)
	var money := VBoxContainer.new()
	money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	money.add_theme_constant_override("separation", 0)
	bottom.add_child(money)
	var ml := HBoxContainer.new()
	ml.add_theme_constant_override("separation", 22)
	money.add_child(ml)
	_total_lbl = _label("", 20, Color.WHITE, false)
	_total_lbl.name = "Total"
	ml.add_child(_total_lbl)
	_after_lbl = _label("", 20, GREEN, false)
	_after_lbl.name = "After"
	ml.add_child(_after_lbl)
	_msg_lbl = _label("", 16, AMBER, false)
	_msg_lbl.name = "Message"
	_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_lbl.custom_minimum_size = Vector2(300, 0)
	money.add_child(_msg_lbl)
	_buy_btn = _button("BUY AND FIT", 20, Vector2(250, 62))
	_buy_btn.name = "Buy"
	_buy_btn.pressed.connect(open_confirm)
	bottom.add_child(_buy_btn)
	_build_dialog()


func _build_dialog() -> void:
	_dialog = PanelContainer.new()
	_dialog.name = "ConfirmDialog"
	_dialog.add_theme_stylebox_override("panel", _box(Color(0.1, 0.11, 0.14, 0.98), 12, Color(0.5, 0.55, 0.6)))
	_dialog.set_anchors_preset(Control.PRESET_CENTER)
	_dialog.custom_minimum_size = Vector2(620, 0)
	add_child(_dialog)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_dialog.add_child(v)
	v.add_child(_label("CONFIRM PURCHASE", 24, Color.WHITE))
	_dialog_lines = VBoxContainer.new()
	_dialog_lines.add_theme_constant_override("separation", 4)
	v.add_child(_dialog_lines)
	_dialog_info = _label("", 16, AMBER, false)
	_dialog_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_dialog_info)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	var back := _button("BACK", 20, Vector2(200, 62))
	back.name = "DialogBack"
	back.pressed.connect(close_confirm)
	h.add_child(back)
	_dialog_confirm = _button("CONFIRM", 20, Vector2(240, 62))
	_dialog_confirm.name = "DialogConfirm"
	_dialog_confirm.pressed.connect(confirm_purchase)
	h.add_child(_dialog_confirm)
	_dialog.hide()


## Space for the screen's rounded corners and the camera cut-out (display safe area).
func _safe_margins(m: MarginContainer) -> void:
	var left := 14.0
	var right := 14.0
	var win := Vector2(DisplayServer.window_get_size())
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	if win.x > 0.0 and OS.has_feature("mobile"):
		var safe := Rect2(DisplayServer.get_display_safe_area())
		left += safe.position.x * vp.x / win.x
		right += maxf(0.0, win.x - safe.end.x) * vp.x / win.x
	m.add_theme_constant_override("margin_left", int(left))
	m.add_theme_constant_override("margin_right", int(right))
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)


func _label(txt: String, size_px: int, c: Color, translate := true) -> Label:
	var l := Label.new()
	l.text = txt
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS if translate else Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", c)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _box(c: Color, r: int, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(r)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	if border.a > 0.0:
		sb.set_border_width_all(2)
		sb.border_color = border
	return sb


func _button(txt: String, size_px: int, min_size: Vector2, translate := true) -> Button:
	var b := Button.new()
	b.text = txt
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS if translate else Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size_px)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_stylebox_override("normal", _box(Color(0.2, 0.22, 0.27), 8))
	b.add_theme_stylebox_override("hover", _box(Color(0.24, 0.27, 0.33), 8))
	b.add_theme_stylebox_override("pressed", _box(Color(0.16, 0.42, 0.7), 8))
	b.add_theme_stylebox_override("hover_pressed", _box(Color(0.16, 0.42, 0.7), 8))
	b.add_theme_stylebox_override("disabled", _box(Color(0.15, 0.16, 0.18), 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.52, 0.55))
	return b


# ------------------------------------------------------------------ categories and parts

## The categories on offer: those with at least one part the game has and this model can show.
func category_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for c: Array in CATEGORIES:
		if not items_of(c[0]).is_empty():
			out.append(c[0])
	return out


func category_slots(cat: String) -> Array:
	for c: Array in CATEGORIES:
		if c[0] == cat:
			return c[2]
	return []


## The catalogue items shown in a category: only the ones the game really has and can show.
func items_of(cat: String) -> Array[CatalogItem]:
	var out: Array[CatalogItem] = []
	for slot: String in category_slots(cat):
		if TruckCatalog.SLOTS.has(slot) and _is_visual(slot) and slot not in visual_slots:
			continue # a look this model cannot show is not offered
		for it in TruckCatalog.for_slot(slot):
			out.append(it)
	return out


func _is_visual(slot: String) -> bool:
	return slot not in ["engine", "gearbox", "retarder", "chassis", "cabin"]


func select_category(cat: String) -> void:
	category = cat
	for k: String in _cat_buttons:
		(_cat_buttons[k] as Button).set_pressed_no_signal(k == cat)
	_fill_list()
	_scroll.scroll_vertical = 0
	if preview:
		match cat:
			"interior":
				preview.set_view("interior")
			"chassis_paint", "wheels":
				preview.set_view("side")
			_:
				if preview.interior:
					preview.set_view("three_quarter")


func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if category == "retarder":
		_list.add_child(_retarder_none_row())
	for it in items_of(category):
		_list.add_child(_row(it))


## Text and state of one item (for the rows and the tests).
func item_status(it: CatalogItem, v := "") -> String:
	var on_truck := state.setup.item_id(it.slot) == it.id and state.setup.variant(it.slot) == v
	var chosen := order.preview.item_id(it.slot) == it.id and order.preview.variant(it.slot) == v
	if on_truck and chosen:
		return "INSTALLED"
	if chosen:
		return "SELECTED"
	if it.stock:
		return "STOCK"
	if state.ownership.owns(it, v):
		return "OWNED"
	return ""


func _row(it: CatalogItem) -> Control:
	var p := PanelContainer.new()
	p.name = "Row_" + it.id
	var sel := order.preview.item_id(it.slot) == it.id
	p.add_theme_stylebox_override("panel", _box(Color(0.17, 0.19, 0.24) if sel else Color(0.15, 0.16, 0.2), 8,
		Color(0.35, 0.65, 1.0) if sel else Color(0, 0, 0, 0)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var name_l := _label(t(it.display_name), 20, Color.WHITE, false)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(name_l)
	var has_variants := it.any_color or not it.variants.is_empty()
	var price_txt := t("Free") if it.stock else MoneyHud.money(it.price)
	var st := item_status(it, order.preview.variant(it.slot) if sel else "")
	var st_txt := price_txt
	if not has_variants and st != "":
		st_txt = t(st) + ("" if st in ["INSTALLED", "STOCK"] else " · " + (t("Owned: free") if state.ownership.owns(it) else price_txt))
	var price_l := _label(st_txt, 18, GREEN if st in ["INSTALLED", "OWNED", "STOCK"] else AMBER, false)
	price_l.name = "Price"
	head.add_child(price_l)
	var spec := _specs(it)
	if spec != "":
		var s := _label(spec, 15, GREY, false)
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(s)
	var warn := _compat_warning(it)
	if warn != "":
		var w := _label("⚠ " + warn, 15, RED, false)
		w.name = "Warning"
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(w)
	if has_variants:
		v.add_child(_variant_chips(it))
	elif not it.stock or it.slot in TruckCatalog.OPTIONAL_SLOTS:
		var b: Button
		if sel and it.slot in TruckCatalog.OPTIONAL_SLOTS:
			b = _button("REMOVE", 18, Vector2(0, 54))
			b.pressed.connect(func() -> void: pick(it.slot, ""))
		else:
			b = _button("SELECTED" if sel else "SELECT", 18, Vector2(0, 54))
			b.disabled = sel or warn != ""
			b.pressed.connect(func() -> void: pick(it.slot, it.id))
		b.name = "Pick"
		v.add_child(b)
	return p


func _retarder_none_row() -> Control:
	var p := PanelContainer.new()
	p.name = "Row_none"
	var sel := order.preview.item_id("retarder") == ""
	p.add_theme_stylebox_override("panel", _box(Color(0.15, 0.16, 0.2), 8, Color(0.35, 0.65, 1.0) if sel else Color(0, 0, 0, 0)))
	var v := VBoxContainer.new()
	p.add_child(v)
	var g := TruckCatalog.get_item(order.preview.item_id("gearbox"))
	var txt := t("No retarder")
	if g and g.specs.get("builtin_retarder", false):
		txt = t("Retarder built in") + " (" + t(g.display_name) + ")"
	v.add_child(_label(txt, 18, GREY, false))
	return p


func _specs(it: CatalogItem) -> String:
	match it.slot:
		"engine":
			return t("%d hp · %d N·m · %s") % [int(it.specs["hp"]), int(it.specs["torque_nm"]),
				t("inline 6") if it.specs["family"] == "inline6" else "V8"]
		"gearbox":
			var r: Array = it.specs["ratios"]
			var s := t("%d gears · %s → %s · max %d N·m") % [r.size(), "%.2f" % r[0], "%.2f" % r[-1], int(it.specs["max_input_torque_nm"])]
			s += "\n" + (t("Retarder built in") if it.specs.get("builtin_retarder", false) else t("No retarder"))
			s += "\n" + t("Ratios: %s") % " · ".join(r.map(func(x: float) -> String: return "%.2f" % x))
			if it.estimated:
				s += " (" + t("estimated values") + ")"
			return s
		"retarder":
			return t("Engine brake: %d N·m") % int(it.specs.get("torque_nm", 0))
		"chassis", "cabin":
			return t("The only one available: other versions are a future update")
	return ""


## Why `it` cannot go with the parts chosen now ("" = it can): engine torque vs gearbox, retarder
## already in the gearbox. Uses the catalogue's own rule (TruckCatalog.incompatibility).
func _compat_warning(it: CatalogItem) -> String:
	if it.slot not in ["engine", "gearbox", "retarder"]:
		return ""
	var trial := order.preview.slots.duplicate(true)
	trial[it.slot] = [it.id, ""]
	var why := TruckCatalog.incompatibility(trial)
	var e := TruckCatalog.get_item(str(trial["engine"][0]))
	var g := TruckCatalog.get_item(str(trial["gearbox"][0]))
	match why:
		"engine_torque_exceeds_gearbox":
			if it.slot == "engine":
				return t("Too much torque for the %s (max %d N·m): choose a stronger gearbox first") % [t(g.display_name), int(g.specs["max_input_torque_nm"])]
			return t("Too weak for the %s (%d N·m)") % [t(e.display_name), int(e.specs["torque_nm"])]
		"retarder_already_built_in":
			return t("Already built into the %s") % t(g.display_name)
	return ""


## Compatibility line shown in the tests / under the engine and gearbox rows when it fits.
func compat_text(it: CatalogItem) -> String:
	var w := _compat_warning(it)
	if w != "":
		return w
	if it.slot == "engine":
		var g := TruckCatalog.get_item(order.preview.item_id("gearbox"))
		return t("Fits the %s (max %d N·m)") % [t(g.display_name), int(g.specs["max_input_torque_nm"])]
	if it.slot == "gearbox":
		var e := TruckCatalog.get_item(order.preview.item_id("engine"))
		return t("Fits the %s (%d N·m)") % [t(e.display_name), int(e.specs["torque_nm"])]
	return ""


func _variant_chips(it: CatalogItem) -> Control:
	var flow := HFlowContainer.new()
	flow.name = "Variants"
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	var vs: Array = []
	if it.has_original():
		vs.append(CatalogItem.ORIGINAL)
	if it.any_color:
		vs.append_array(PALETTE)
	for x in it.variants:
		if x != CatalogItem.ORIGINAL:
			vs.append(x)
	var cur_sel := order.preview.item_id(it.slot) == it.id
	var cur_v := order.preview.variant(it.slot) if cur_sel else "-"
	for x: String in vs:
		var b: Button
		var owned := state.ownership.owns(it, x)
		if CatalogItem.is_color(x):
			b = _button("✓" if owned else "", 18, Vector2(54, 54), false)
			var c := Color(x)
			b.add_theme_stylebox_override("normal", _box(c, 8, Color.WHITE if x == cur_v else Color(0.4, 0.4, 0.45)))
			b.add_theme_stylebox_override("hover", _box(c, 8, Color.WHITE))
			b.add_theme_stylebox_override("pressed", _box(c, 8, Color.WHITE))
			b.add_theme_color_override("font_color", Color.BLACK if c.get_luminance() > 0.5 else Color.WHITE)
		else:
			b = _button(t(x) + (" ✓" if owned and x != CatalogItem.ORIGINAL else ""), 16, Vector2(110, 54), false)
			if x == cur_v:
				b.add_theme_stylebox_override("normal", _box(Color(0.16, 0.42, 0.7), 8, Color.WHITE))
		b.name = "V_" + x.trim_prefix("#")
		b.tooltip_text = x
		b.pressed.connect(func() -> void: pick(it.slot, it.id, x))
		flow.add_child(b)
	if it.slot in TruckCatalog.OPTIONAL_SLOTS and cur_sel:
		var r := _button("REMOVE", 16, Vector2(110, 54))
		r.name = "V_remove"
		r.pressed.connect(func() -> void: pick(it.slot, ""))
		flow.add_child(r)
	return flow


## Tries a part on the preview truck. "" = done; else why not (nothing changes).
func pick(slot: String, item_id: String, variant := "") -> String:
	if order == null or order.closed:
		return "closed"
	var why := order.select(slot, item_id, variant)
	if why != "":
		message = why
		_msg_lbl.text = t(why) if t(why) != why else t("Not compatible") + ": " + why
		_msg_lbl.add_theme_color_override("font_color", RED)
		return why
	message = ""
	_msg_lbl.text = ""
	if preview:
		preview.show_setup(order.preview)
	_fill_list()
	_refresh_money()
	return ""


func undo_changes() -> void:
	if order == null or order.closed:
		return
	for s in TruckCatalog.SLOTS:
		order.revert(s)
	if preview:
		preview.show_setup(order.preview)
	message = "Changes undone"
	_msg_lbl.text = t(message)
	_msg_lbl.add_theme_color_override("font_color", AMBER)
	_fill_list()
	_refresh_money()


# ------------------------------------------------------------------ money and purchase

func _refresh_money() -> void:
	if state == null:
		return
	var bal := state.economy.balance
	var tot := order.total() if order else 0
	_balance_lbl.text = t("Balance: %s") % MoneyHud.money(bal)
	_total_lbl.text = t("Changes: %s") % MoneyHud.money(tot)
	_after_lbl.text = t("After: %s") % MoneyHud.money(bal - tot)
	_after_lbl.add_theme_color_override("font_color", GREEN if bal - tot >= 0 else RED)
	var changes := order != null and not order.closed and order.has_changes()
	_buy_btn.disabled = not changes
	_buy_btn.text = t("NO CHANGES") if not changes else (t("FIT (FREE)") if tot == 0 else t("BUY AND FIT"))
	if changes and tot > bal:
		_msg_lbl.text = t("Not enough money: %s missing") % MoneyHud.money(tot - bal)
		_msg_lbl.add_theme_color_override("font_color", RED)


func _process(_delta: float) -> void:
	if visible and state and _balance_lbl and not _balance_lbl.text.ends_with(MoneyHud.money(state.economy.balance)):
		_refresh_money()


## The confirmation: each change with its price, the total and the balance after.
func open_confirm() -> void:
	if order == null or order.closed or not order.has_changes():
		return
	for c in _dialog_lines.get_children():
		_dialog_lines.remove_child(c)
		c.queue_free()
	for l: Dictionary in order.lines():
		var h := HBoxContainer.new()
		var it := TruckCatalog.get_item(str(l["item"]))
		var nm := t("REMOVE") + " " + t(TruckCatalog.for_slot(str(l["slot"]))[0].display_name) if it == null else t(it.display_name)
		var v := str(l["variant"])
		if v != "":
			nm += " (" + (t(v) if not CatalogItem.is_color(v) else v) + ")"
		var a := _label(nm, 18, Color.WHITE, false)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		var pr := int(l["price"])
		h.add_child(_label(t("Owned: free") if bool(l["owned"]) and it != null else (MoneyHud.money(pr) if pr > 0 else t("Free")), 18, GREEN if pr == 0 else AMBER, false))
		_dialog_lines.add_child(h)
	var bal := state.economy.balance
	var tot := order.total()
	for row: Array in [["Balance now", bal, Color.WHITE], ["Total to pay", tot, AMBER], ["Balance after the purchase", bal - tot, GREEN if bal >= tot else RED]]:
		var h := HBoxContainer.new()
		var a := _label(t(row[0]), 20, row[2], false)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(_label(MoneyHud.money(int(row[1])), 20, row[2], false))
		_dialog_lines.add_child(h)
	var ok := bal >= tot
	_dialog_confirm.disabled = not ok
	_dialog_info.text = "" if ok else t("Not enough money: %s missing") % MoneyHud.money(tot - bal)
	_dialog.show()
	_dialog.reset_size()
	_dialog.position = (size - _dialog.size) * 0.5


func close_confirm() -> void:
	_dialog.hide()


func dialog_open() -> bool:
	return _dialog != null and _dialog.visible


## CONFIRM: charges once and fits the parts (PurchaseOrder.confirm), or changes nothing at all.
func confirm_purchase() -> PurchaseOrder.Result:
	if order == null:
		return PurchaseOrder.Result.ALREADY_CLOSED
	var tot := order.total()
	var r := order.confirm()
	_dialog.hide()
	match r:
		PurchaseOrder.Result.OK:
			message = "Purchase done: %s paid" if tot > 0 else "Parts fitted (already owned, nothing paid)"
			_msg_lbl.text = t(message) % MoneyHud.money(tot) if tot > 0 else t(message)
			_msg_lbl.add_theme_color_override("font_color", GREEN)
			order = state.new_order() # shopping goes on from the truck as it is now
			if preview:
				preview.show_setup(order.preview)
		PurchaseOrder.Result.INSUFFICIENT_FUNDS:
			message = "Not enough money: nothing was charged and nothing changed"
			_msg_lbl.text = t(message)
			_msg_lbl.add_theme_color_override("font_color", RED)
		PurchaseOrder.Result.INCOMPATIBLE:
			message = "That combination is not allowed: nothing was charged"
			_msg_lbl.text = t(message)
			_msg_lbl.add_theme_color_override("font_color", RED)
	_fill_list()
	_refresh_money()
	return r


# ------------------------------------------------------------------ back / escape

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		_on_back.call_deferred()


func _on_back() -> void:
	# the driving scene's own back handling may have opened the pause menu in the same frame
	await get_tree().process_frame
	if not visible:
		return
	if dialog_open():
		close_confirm()
		_hide_pause_menu()
	else:
		exit()


func _hide_pause_menu() -> void:
	var m: Variant = driving.get("menu") if driving else null
	if m is Control and (m as Control).visible:
		(m as Control).hide()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		if dialog_open():
			close_confirm()
		else:
			exit()
		get_viewport().set_input_as_handled()
