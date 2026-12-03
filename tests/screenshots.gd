## Saca capturas del juego (con gráficos de verdad) para revisarlo sin un móvil.
## Uso: godot --path . -s res://tests/screenshots.gd -- <carpeta_de_salida>
extends SceneTree

var main
var frame := 0
var out_dir := "user://capturas"

# [frame, nombre, cámara, hora, clima, luces]
const SHOTS := [
	[240, "1_dia_detras", 0, 10.0, 0, false],
	[300, "2_cabina", 1, 10.0, 0, false],
	[360, "3_lejos", 2, 17.5, 1, false],
	[480, "4_lluvia_cabina", 1, 13.0, 2, true],
	[560, "5_noche", 0, 22.5, 0, true],
	[640, "6_paisaje", 2, 15.0, 0, false],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if main.get_script() == null or not ("truck" in main):
		print("ERROR: no se pudo cargar el script principal")
		quit(3)
		return true
	if main.truck == null or main.truck.tractor == null:
		if frame > 680:
			print("ERROR: el camión no se ha creado")
			quit(3)
			return true
		return false
	var truck = main.truck
	# Simula un dedo sobre el pedal (gas al principio, freno al final)
	var pedal := "gas" if frame > 60 and frame < 420 else ("brake" if frame >= 420 and frame < 500 else "")
	main.hud.touches[99] = {"role": pedal, "pos": Vector2.ZERO, "start": Vector2.ZERO}
	for s in SHOTS:
		var at: int = s[0]
		if frame == at - 40:
			if main.cam_mode != s[2]:
				main.cam_mode = s[2]
				main._apply_camera()
			main.hours = s[3]
			main.weather = s[4]
			main.rain_amount = 1.0 if s[4] == 2 else 0.0
			main.wetness = main.rain_amount
			truck.lights_on = s[5]
			truck.wipers_on = s[4] == 2
		elif frame == at:
			var img := root.get_texture().get_image()
			var path := "%s/%s.png" % [out_dir, s[1]]
			img.save_png(path)
			var small := img.duplicate()
			small.resize(960, int(960.0 * img.get_height() / img.get_width()))
			small.save_jpg(path.replace(".png", "_mini.jpg"), 0.78)
			print("Captura guardada: ", path)
	if frame > 680:
		quit(0)
		return true
	return false
