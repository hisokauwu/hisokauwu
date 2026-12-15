## Interface language: Latin American Spanish (default) or English.
## The English texts in the scripts are the keys; the Spanish table below is registered with
## Godot's TranslationServer, so Label / Button texts follow the language by themselves and the
## custom-drawn driving UI translates through UiGeom.text*(). Formatted texts translate their
## format string first: I18n.t("Cruise control set: %d km/h") % kmh.
## The choice is saved in user://settings.cfg ([general] language).
class_name I18n
extends RefCounted

const FILE := "user://settings.cfg"
const DEFAULT := "es_419"
const LANGUAGES := ["es_419", "en"]
const NAMES := {"es_419": "Español (Latinoamérica)", "en": "English"}
const MENU_NAMES := {"es_419": "ESPAÑOL (LATINOAMÉRICA)", "en": "ENGLISH"} ## language menu buttons
const SHORT_NAMES := {"es_419": "ESPAÑOL", "en": "ENGLISH"} ## pause menu item

static var _registered := false
static var _current := ""


## Registers the table and applies the saved language (Spanish when nothing was saved).
static func setup() -> void:
	if not _registered:
		var table := Translation.new()
		table.locale = "es"
		for k in ES:
			table.add_message(k, ES[k])
		TranslationServer.add_translation(table)
		_registered = true
	if _current == "":
		_apply(load_saved())


static func load_saved() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		var code := str(cfg.get_value("general", "language", DEFAULT))
		if code in LANGUAGES:
			return code
	return DEFAULT


static func current() -> String:
	if _current == "":
		setup()
	return _current


## Switches the language and saves the choice (save = false: only for this run, used by tests).
static func set_language(code: String, save := true) -> void:
	if code not in LANGUAGES:
		return
	setup()
	_apply(code)
	if save:
		var cfg := ConfigFile.new()
		cfg.load(FILE) # keep other settings, if any
		cfg.set_value("general", "language", code)
		cfg.save(FILE)


static func language_name(code := "") -> String:
	return NAMES.get(code if code != "" else current(), code)


static func t(s: String) -> String:
	if s == "":
		return s
	return String(TranslationServer.translate(s))


static func _apply(code: String) -> void:
	_current = code
	TranslationServer.set_locale(code)


## English key -> Latin American Spanish.
const ES := {
	# --- driving: messages
	"Press ENGINE START/STOP, select D, then press the accelerator": "Presiona ARRANQUE/PARADA DEL MOTOR, selecciona D y pisa el acelerador",
	"Control layout saved": "Disposición de controles guardada",
	"Layout changes discarded": "Cambios en la disposición descartados",
	"Truck reset": "Camión reiniciado",
	"Screenshot saved: %s": "Captura guardada: %s",
	"Screenshot failed (error %d)": "No se pudo guardar la captura (error %d)",
	"Language: %s": "Idioma: %s",
	"Stop the truck before selecting %s": "Detén el camión antes de seleccionar %s",
	"Reverse selected – slowing to a stop, then reversing": "Reversa seleccionada: frenando hasta detenerse y luego en reversa",
	"Drive selected – slowing to a stop, then driving forward": "Avance seleccionado: frenando hasta detenerse y luego hacia adelante",
	"Select D to shift": "Selecciona D para cambiar de marcha",
	"Downshift refused (engine speed)": "Reducción rechazada (revoluciones del motor)",
	"Manual gear shifting (+ / −)": "Cambios manuales (+ / −)",
	"Automatic gearbox": "Caja automática",
	"%s view": "Vista: %s",
	"Chase": "Exterior",
	"Cabin": "Cabina",
	"Wheel": "Rueda",
	"Frame-rate cap: %d FPS": "Límite de cuadros: %d FPS",
	"Seatbelt fastened": "Cinturón abrochado",
	"Seatbelt unfastened": "Cinturón desabrochado",
	"Wipers: pending – the model has no separate wiper parts to animate": "Limpiaparabrisas: pendiente – el modelo no tiene piezas de limpiaparabrisas para animar",
	"Steering: wheel": "Dirección: volante",
	"Steering: ◀ ▶ buttons": "Dirección: botones ◀ ▶",
	"Parking brake released": "Freno de estacionamiento liberado",
	"Engine is off – press ENGINE START/STOP": "El motor está apagado – presiona ARRANQUE/PARADA DEL MOTOR",
	"Cruise control off": "Control crucero desactivado",
	"Cruise control: drive in D above %d km/h": "Control crucero: conduce en D a más de %d km/h",
	"Cruise control set: %d km/h": "Control crucero fijado: %d km/h",
	"Hill-hold on": "Asistente de pendiente activado",
	"Hill-hold off": "Asistente de pendiente desactivado",
	# --- driving: pause menu
	"PAUSED": "PAUSA",
	"MENU": "MENÚ",
	"RESUME": "CONTINUAR",
	"EDIT CONTROL LAYOUT": "EDITAR CONTROLES",
	"FRAME CAP: %d FPS": "LÍMITE: %d FPS",
	"LANGUAGE: %s": "IDIOMA: %s",
	"RESET TRUCK…": "REINICIAR CAMIÓN…",
	"BACK TO INSPECTION": "VOLVER A INSPECCIÓN",
	"LANGUAGE": "IDIOMA",
	"BACK": "VOLVER",
	"GRAPHICS…": "GRÁFICOS…",
	"GRAPHICS": "GRÁFICOS",
	"PRESET: PERFORMANCE": "PERFIL: RENDIMIENTO",
	"PRESET: BALANCED": "PERFIL: EQUILIBRADO",
	"PRESET: QUALITY": "PERFIL: CALIDAD",
	"TREE DENSITY: %s": "DENSIDAD ÁRBOLES: %s",
	"TREE DISTANCE: %s": "DISTANCIA ÁRBOLES: %s",
	"ANISOTROPIC: %s": "FILTRO ANISOTRÓPICO: %s",
	"SHADOWS: %s": "SOMBRAS: %s",
	"TEXTURES: %s": "TEXTURAS: %s",
	"3D RESOLUTION: %s": "RESOLUCIÓN 3D: %s",
	"ANTI-ALIASING: %s": "ANTIALIASING: %s",
	"FPS LIMIT: %s": "LÍMITE FPS: %s",
	"AUTO RESOLUTION: %s": "RESOLUCIÓN AUTO: %s",
	"LOW": "BAJA",
	"MEDIUM": "MEDIA",
	"HIGH": "ALTA",
	"SHORT": "CORTA",
	"LONG": "LARGA",
	"OFF": "NO",
	"ON": "SÍ",
	"VERY LONG": "MUY LARGA",
	"WEATHER: %s": "TIEMPO: %s",
	"DAY WITH FOG": "DÍA CON NIEBLA",
	"CLEAR": "DESPEJADO",
	"CLOUDY": "NUBLADO",
	"RAIN": "LLUVIA",
	"FOG": "NIEBLA",
	"IMAGE FILTERS…": "FILTROS DE IMAGEN…",
	"IMAGE FILTERS": "FILTROS DE IMAGEN",
	"LOOK: ORIGINAL": "ESTILO: ORIGINAL",
	"LOOK: REALISTIC": "ESTILO: REALISTA",
	"LOOK: CINEMATIC": "ESTILO: CINEMATOGRÁFICO",
	"TONEMAPPING: %s": "TONEMAPPING: %s",
	"COLOR GRADING: %s": "CORRECCIÓN DE COLOR: %s",
	"LUT: %s": "LUT: %s",
	"BLOOM: %s": "BLOOM: %s",
	"VIGNETTE: %s": "VIÑETA: %s",
	"ORIGINAL": "ORIGINAL",
	"NATURAL": "NATURAL",
	"CINEMATIC": "CINE",
	"WARM": "CÁLIDA",
	"COOL": "FRÍA",
	"CONTROLS…": "CONTROLES…",
	"CONTROLS": "CONTROLES",
	"STEERING: WHEEL": "DIRECCIÓN: VOLANTE",
	"STEERING: ◀ ▶ ARROWS": "DIRECCIÓN: FLECHAS ◀ ▶",
	"STEERING SENSITIVITY: %d %%": "SENSIBILIDAD DE DIRECCIÓN: %d %%",
	"Steering sensitivity: %d %%": "Sensibilidad de dirección: %d %%",
	"RESET TRUCK?": "¿REINICIAR CAMIÓN?",
	"RESET TRUCK": "REINICIAR CAMIÓN",
	"CANCEL": "CANCELAR",
	"The truck goes back to the start, upright, parking brake on.": "El camión vuelve al inicio, derecho y con el freno de estacionamiento puesto.",
	# --- driving: controls (names shown in the layout editor) and labels
	"Pause": "Pausa",
	"Camera view": "Vista de cámara",
	"Screenshot": "Captura de pantalla",
	"Panel tab": "Pestaña del panel",
	"Horn": "Claxon",
	"Headlights": "Faros",
	"High beams": "Luces largas",
	"Low beams": "Luces de cruce",
	"Headlights off": "Luces apagadas",
	"Left turn signal": "Direccional izquierda",
	"Right turn signal": "Direccional derecha",
	"Hazard lights": "Luces de emergencia",
	"Reset truck": "Reiniciar camión",
	"Wipers (pending)": "Limpiaparabrisas (pendiente)",
	"Seatbelt": "Cinturón de seguridad",
	"Menu": "Menú",
	"Gear selector": "Selector de marchas",
	"Shift up (+)": "Subir marcha (+)",
	"Shift down (−)": "Bajar marcha (−)",
	"Cruise control": "Control crucero",
	"Hill-hold": "Asistente de pendiente",
	"Parking brake": "Freno de estacionamiento",
	"Engine start/stop": "Arranque/parada del motor",
	"Steering wheel": "Volante",
	"Steer left": "Girar a la izquierda",
	"Steer right": "Girar a la derecha",
	"Steering mode": "Modo de dirección",
	"Brake pedal": "Pedal de freno",
	"Accelerator pedal": "Pedal del acelerador",
	"Instrument cluster": "Tablero de instrumentos",
	"ENGINE\nSTART\nSTOP": "MOTOR\nARRANQUE\nPARADA",
	"HOLD": "RET",
	"ENG": "MOT",
	"%s view   %d FPS (cap %d)": "Vista: %s   %d FPS (límite %d)",
	"TRIP %.1f km   %d:%02d:%02d": "VIAJE %.1f km   %d:%02d:%02d",
	# --- driving: layout editor
	"RESET\nCONTROL": "REINICIAR\nCONTROL",
	"RESET\nALL": "REINICIAR\nTODO",
	"SAVE": "GUARDAR",
	"EDIT LAYOUT – drag a control to move it · drag its corner square or pinch to resize":
		"EDITAR CONTROLES – arrastra un control para moverlo · arrastra su esquina o pellizca para cambiar el tamaño",
	# --- inspection viewer
	"GENERIC TRACTOR UNIT - INSPECTION  (not an authentic Scania S 770)": "TRACTOCAMIÓN GENÉRICO - INSPECCIÓN  (no es un Scania S 770 auténtico)",
	"Camera views": "Vistas de cámara",
	"3/4 front": "3/4 frontal",
	"Front": "Frente",
	"Left side": "Lado izquierdo",
	"Right side": "Lado derecho",
	"Rear": "Atrás",
	"Top": "Arriba",
	"Cabin (driver)": "Cabina (conductor)",
	"Front wheel": "Rueda delantera",
	"Rear wheels": "Ruedas traseras",
	"Zoom +": "Acercar",
	"Zoom -": "Alejar",
	"Hide UI": "Ocultar interfaz",
	"Show UI": "Mostrar interfaz",
	"Drive": "Conducir",
	"Materials": "Materiales",
	"Wheels": "Ruedas",
	"Info": "Información",
	"Original (GLB)": "Original (GLB)",
	"Enhanced PBR": "PBR mejorado",
	"Inspect material (%d)": "Inspeccionar material (%d)",
	"- none -": "- ninguno -",
	"< Prev": "< Anterior",
	"Next >": "Siguiente >",
	"Focus camera": "Enfocar cámara",
	"Steering (front axle + steering wheel)": "Dirección (eje delantero + volante)",
	"Centre steering": "Centrar dirección",
	"Wheel rotation preview": "Vista previa del giro de ruedas",
	"Rolling speed: %d km/h": "Velocidad de rodado: %d km/h",
	"Visual preview only (no vehicle physics). Steering ratio %.0f:1. Wheel nodes from the GLB: Wheel_1_Left/Right (front, single), Wheel_2_Left/Right (rear, dual). Radius %.2f m.":
		"Solo vista previa visual (sin física del vehículo). Relación de dirección %.0f:1. Nodos de rueda del GLB: Wheel_1_Left/Right (delanteras, sencillas), Wheel_2_Left/Right (traseras, dobles). Radio %.2f m.",
	"Generic truck/diesel recordings - NOT authentic Scania S 770 V8 audio.": "Grabaciones genéricas de camión/diésel - NO es audio auténtico del Scania S 770 V8.",
	"Audio": "Audio",
	"Engine": "Motor",
	"Engine: %s": "Motor: %s",
	"off": "apagado",
	"starting": "arrancando",
	"running": "encendido",
	"stopping": "apagándose",
	"Start": "Arrancar",
	"Stop": "Detener",
	"Rev": "Acelerar",
	"Loop: %s": "Bucle: %s",
	"Turbo": "Turbo",
	"Brakes": "Frenos",
	"Environment": "Entorno",
	"Effects": "Efectos",
	"Engine (individual clips)": "Motor (clips individuales)",
	"Stop all audio": "Detener todo el audio",
	"Generic tractor unit. Not a Scania S 770: no Scania branding or licence.": "Tractocamión genérico. No es un Scania S 770: sin marca ni licencia de Scania.",
	"[b]Model[/b]: tractor-unit.glb (original, unmodified)": "[b]Modelo[/b]: tractor-unit.glb (original, sin modificar)",
	"[b]Credits / licences[/b]": "[b]Créditos / licencias[/b]",
	"[b]Controls[/b]": "[b]Controles[/b]",
	"Drag: orbit.  Pinch / wheel: zoom.  Two-finger / right-drag: pan.": "Arrastrar: girar.  Pellizcar / rueda: zoom.  Dos dedos / arrastre derecho: desplazar.",
	"Mode: [b]%s[/b]\nPick a material to highlight its surfaces (orange pulse) and read its properties.\nCategories: %s":
		"Modo: [b]%s[/b]\nElige un material para resaltar sus superficies (pulso naranja) y ver sus propiedades.\nCategorías: %s",
	"Original GLB materials": "Materiales originales del GLB",
	"Enhanced PBR set": "Conjunto PBR mejorado",
	"Road wheels: %+.1f deg   Steering wheel: %+.0f deg": "Ruedas: %+.1f°   Volante: %+.0f°",
	"FPS %d   draw calls %d   primitives %d   video mem %.0f MB": "FPS %d   llamadas de dibujo %d   primitivas %d   memoria de video %.0f MB",
}
