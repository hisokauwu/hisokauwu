## Live instrument cluster of the cab (visual only, reads the truck, changes nothing).
## A small 2D viewport draws the V2 cluster artwork (scania_instrument_cluster_texture_2048x1024.png)
## and, over it, what the artwork cannot show: the needles of the rev counter and the speedometer,
## and the speed and gear in the centre box. The cab's PANEL_cuadro mesh shows this viewport.
##
## Dial geometry, measured on the 2048×1024 artwork: rev counter centre (500, 510), speedometer
## centre (1548, 510), 31 ticks every 9° from 225° (lower left) clockwise to -45° (lower right).
## Rev counter "x100": 100 rpm per tick -> 0–3000 rpm. Speedometer: 4 km/h per tick -> 0–120 km/h.
## Centre box: inside the frame x 858–1190, y 307–728 (speed/unit/gear redrawn, "LIVE DATA" kept).
class_name CabInstrumentCluster
extends SubViewport

const ART := "res://assets/models/scania_interior/textures_v2/scania_instrument_cluster_texture_2048x1024.png"
const ART_SIZE := Vector2(2048.0, 1024.0)
const RPM_CENTRE := Vector2(500.0, 510.0)
const KMH_CENTRE := Vector2(1548.0, 510.0)
const START_DEG := 225.0 ## needle at 0
const SWEEP_DEG := 270.0 ## clockwise, to full scale
const RPM_MAX := 3000.0
const KMH_MAX := 120.0
const NEEDLE_LEN := 300.0
const BOX := Rect2(866.0, 314.0, 316.0, 326.0) ## redrawn part of the centre box (above "LIVE DATA")
const BOX_BG := Color8(18, 24, 29)
const UPDATE_HZ := 20.0

var truck: TruckVehicle
var speed_shown := 0 ## last values drawn (for the tests)
var gear_shown := ""
var rpm_shown := 0.0
var _art: Texture2D
var _canvas: Control
var _timer := 0.0


func _init() -> void:
	size = Vector2i(768, 384)
	disable_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_canvas = Control.new()
	_canvas.size = Vector2(size)
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # 2048 artwork drawn at 768
	_canvas.draw.connect(_draw_cluster)
	add_child(_canvas)


func _ready() -> void:
	_art = load(ART) as Texture2D


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0 / UPDATE_HZ
	if truck:
		rpm_shown = truck.drivetrain.rpm if truck.drivetrain else 0.0
		speed_shown = roundi(absf(truck.speed_kmh()))
		gear_shown = gear_text(truck.drivetrain)
	_canvas.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


## Gear as the HUD shows it: A3 / M3 in drive, else the selector (P, R, N).
static func gear_text(d: TruckDrivetrain) -> String:
	if d == null:
		return "N"
	if d.selector == "D" and (d.gear > 0 or d.shifting):
		var g := d._shift_target if d.shifting else d.gear
		return ("M" if d.manual else "A") + str(g)
	return d.selector if d.selector != "D" else "N"


## Needle direction for value v of full scale vmax (0 at START_DEG, clockwise), y down.
static func needle_dir(v: float, vmax: float) -> Vector2:
	var deg := START_DEG - SWEEP_DEG * clampf(v / vmax, 0.0, 1.0)
	return Vector2(cos(deg_to_rad(deg)), -sin(deg_to_rad(deg)))


func _draw_cluster() -> void:
	var k := Vector2(size) / ART_SIZE # artwork pixels -> viewport pixels
	var s := k.x
	if _art:
		_canvas.draw_texture_rect(_art, Rect2(Vector2.ZERO, Vector2(size)), false)
	var font := ThemeDB.fallback_font
	# centre box: speed, unit, divider, gear
	_canvas.draw_rect(Rect2(BOX.position * k, BOX.size * k), BOX_BG)
	var w := BOX.size.x * s
	var x0 := BOX.position.x * s
	_canvas.draw_string(font, Vector2(x0, 455.0 * s), str(speed_shown), HORIZONTAL_ALIGNMENT_CENTER, w,
		int(150.0 * s), Color8(236, 240, 242))
	_canvas.draw_string(font, Vector2(x0, 528.0 * s), "km/h", HORIZONTAL_ALIGNMENT_CENTER, w,
		int(40.0 * s), Color8(170, 180, 188))
	_canvas.draw_line(Vector2(900.0, 557.0) * k, Vector2(1148.0, 557.0) * k, Color8(70, 80, 88), maxf(4.0 * s, 1.0))
	_canvas.draw_string(font, Vector2(x0, 612.0 * s), "GEAR  " + gear_shown, HORIZONTAL_ALIGNMENT_CENTER, w,
		int(56.0 * s), Color8(168, 216, 182))
	# needles
	for dial in [[RPM_CENTRE, rpm_shown, RPM_MAX], [KMH_CENTRE, float(speed_shown), KMH_MAX]]:
		var c: Vector2 = dial[0] * k
		var d := needle_dir(dial[1], dial[2])
		_canvas.draw_line(c - d * 40.0 * s, c + d * NEEDLE_LEN * s, Color8(255, 96, 40), maxf(12.0 * s, 2.0), true)
		_canvas.draw_circle(c, 26.0 * s, Color8(60, 66, 72))
		_canvas.draw_circle(c, 14.0 * s, Color8(180, 186, 190))
