## Neutral palette (black, dark grey, silver, white) and the shared drawing of the control bezels.
## Lamp colours (green, amber, red) are used only for indicator lamps, like a real dashboard.
## Style boxes are cached: drawing a control costs a few canvas commands and no allocation.
class_name UiTheme
extends RefCounted

const BLACK := Color(0.035, 0.036, 0.04, 0.92)
const BODY := Color(0.10, 0.104, 0.112, 0.94)
const BODY_ACTIVE := Color(0.23, 0.235, 0.25, 0.96)
const BODY_DOWN := Color(0.33, 0.335, 0.35, 0.98)
const RIM := Color(0.60, 0.61, 0.64, 1.0) ## silver bezel
const RIM_DARK := Color(0.26, 0.265, 0.28, 1.0)
const SILVER := Color(0.78, 0.79, 0.81, 1.0) ## icons and text at rest
const WHITE := Color(0.97, 0.97, 0.98, 1.0)
const DIM := Color(0.36, 0.37, 0.39, 1.0) ## unlit lamps
const LAMP_GREEN := Color(0.35, 0.9, 0.35)
const LAMP_AMBER := Color(1.0, 0.68, 0.15)
const LAMP_RED := Color(0.95, 0.25, 0.2)
const LAMP_BLUE := Color(0.35, 0.6, 1.0)

static func font() -> Font:
	return ThemeDB.fallback_font


static func _body(state: int) -> Color:
	return [BODY, BODY_ACTIVE, BODY_DOWN][state]


## Rounded-rectangle button: soft shadow, silver rim, dark body. state 0 rest, 1 active, 2 pressed.
static func rect_button(g: UiGeom, r: Rect2, state: int) -> void:
	var radius := minf(minf(r.size.x, r.size.y) * 0.24, 16.0)
	g.rrect(Rect2(r.position + Vector2(0.0, 2.0), r.size), radius, Color(0, 0, 0, 0.45), 3.0)
	g.rrect(r, radius, RIM)
	g.rrect(r.grow(-2.0), radius - 2.0, _body(state))
	g.rect(Rect2(r.position.x + radius, r.position.y + 2.5, r.size.x - radius * 2.0, 1.0), Color(1, 1, 1, 0.08), 0.5)


## Round button.
static func round_button(g: UiGeom, c: Vector2, radius: float, state: int) -> void:
	g.circle(c + Vector2(0.0, 2.0), radius + 1.0, Color(0, 0, 0, 0.45), 3.0)
	g.circle(c, radius, RIM)
	g.circle(c, radius - 2.5, RIM_DARK)
	g.circle(c, radius - 4.0, _body(state))
	g.arc(c, radius - 5.0, PI * 1.15, PI * 1.85, 1.5, Color(1, 1, 1, 0.08))


## Panel behind grouped controls (gear selector, menus).
static func panel(g: UiGeom, r: Rect2) -> void:
	rect_button(g, r, 0)
