## Phase C: the speed limiter in the pause menu (world scene). One page of the driving scene's own
## menu: ON / OFF, −5 / +5 km/h and BACK. Every change is applied to the truck at once and saved
## with the game (GameState.set_limiter). Off = no speed limit at all.
class_name LimiterMenu
extends RefCounted

const ITEM := "limiter" ## the pause menu entry
const ES := {
	"SPEED LIMITER…": "LIMITADOR DE VELOCIDAD…",
	"SPEED LIMITER": "LIMITADOR DE VELOCIDAD",
	"LIMITER: ON": "LIMITADOR: ENCENDIDO",
	"LIMITER: OFF": "LIMITADOR: APAGADO",
	"− 5 KM/H": "− 5 KM/H",
	"+ 5 KM/H": "+ 5 KM/H",
	"Limit: %d km/h": "Límite: %d km/h",
	"Off: no speed limit (the engine and the gears decide the top speed)":
		"Apagado: sin límite de velocidad (el motor y las marchas deciden la máxima)",
	"Speed limiter: %d km/h": "Limitador: %d km/h",
	"Speed limiter off": "Limitador apagado",
}
static var _texts_added := false


static func register_texts() -> void:
	if _texts_added:
		return
	var tr := Translation.new()
	tr.locale = "es_419"
	for k: String in ES:
		tr.add_message(k, ES[k])
	TranslationServer.add_translation(tr)
	_texts_added = true


static func body(gs: GameState) -> String:
	if not gs.limiter_on:
		return I18n.t("Off: no speed limit (the engine and the gears decide the top speed)")
	return I18n.t("Limit: %d km/h") % roundi(gs.limiter_kmh)


static func open(menu: UiMenu, gs: GameState) -> void:
	register_texts()
	menu.open("SPEED LIMITER", [
		["lim_on", "LIMITER: ON"],
		["lim_off", "LIMITER: OFF"],
		["lim_down", "− 5 KM/H"],
		["lim_up", "+ 5 KM/H"],
		["back", "BACK"],
	], body(gs))
	menu.item_button("lim_on").set_lit(gs.limiter_on)
	menu.item_button("lim_off").set_lit(not gs.limiter_on)


## Handles a menu item; true when it was one of the limiter's (the page is shown again).
static func handle(item: String, menu: UiMenu, gs: GameState) -> bool:
	match item:
		ITEM:
			pass
		"lim_on":
			gs.set_limiter(true, gs.limiter_kmh)
		"lim_off":
			gs.set_limiter(false, gs.limiter_kmh)
		"lim_down":
			gs.set_limiter(true, gs.limiter_kmh - Powertrain.LIMITER_STEP_KMH)
		"lim_up":
			gs.set_limiter(true, gs.limiter_kmh + Powertrain.LIMITER_STEP_KMH)
		_:
			return false
	open(menu, gs)
	return true
