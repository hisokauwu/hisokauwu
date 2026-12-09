## Automatic resolution (graphics settings, "AUTO RESOLUTION: ON"; 9 Dec 2026). Watches the frame
## time once per second (and the GPU's time for the 3D picture where the driver reports it):
##   - slow for SLOW_WINDOWS seconds in a row (frames more than 12 % over the FPS limit's frame
##     time, or the GPU busy more than 92 % of it): the 3D scale goes down one STEP (5 %);
##   - plenty of room for FAST_WINDOWS seconds in a row (frames on time and the GPU under 65 %
##     of the frame time; without a GPU timer: on time for a long while): up one STEP;
##   - never below MIN_SCALE, never above the 3D render scale the player chose, at most one
##     change per COOLDOWN s and no rise within RISE_WAIT s of a drop (no back-and-forth);
##   - only the 3D picture: Viewport.scaling_3d_scale (the HUD and menus stay sharp).
## Off: does nothing, and the chosen scale is drawn exactly (GraphicsSettings.effective_scale).
class_name AutoResolution
extends Node

const STEP := 0.05
const MIN_SCALE := 0.5
const SLOW_WINDOWS := 2
const FAST_WINDOWS := 5
const FAST_WINDOWS_NO_GPU := 10
const COOLDOWN := 3.0
const RISE_WAIT := 8.0

var _acc := 0.0
var _frames := 0
var _gpu_acc := 0.0
var _slow := 0
var _fast := 0
var _since_change := 100.0
var _since_drop := 100.0
var changes := 0 ## (tests and the report)
var last_reason := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _process(delta: float) -> void:
	if GraphicsSettings.get_value("auto_res") != "on":
		_reset_windows()
		return
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	feed(delta, gpu)


func _reset_windows() -> void:
	_acc = 0.0
	_frames = 0
	_gpu_acc = 0.0
	_slow = 0
	_fast = 0


## One frame: its time (s) and the GPU's time for it (ms, 0 = not known). Public for the tests.
func feed(frame_s: float, gpu_ms: float) -> void:
	if GraphicsSettings.get_value("auto_res") != "on":
		_reset_windows()
		return
	_acc += frame_s
	_frames += 1
	_gpu_acc += gpu_ms
	_since_change += frame_s
	_since_drop += frame_s
	if _acc < 1.0:
		return
	var avg := _acc / _frames
	var gpu := _gpu_acc / _frames
	_reset_windows_keep_counts()
	var budget := 1.0 / maxf(float(GraphicsSettings.target_fps()), 1.0)
	var slow := avg > budget * 1.12 or (gpu > 0.0 and gpu > budget * 1000.0 * 0.92)
	var fast := avg <= budget * 1.05 and (gpu <= 0.0 or gpu < budget * 1000.0 * 0.65)
	_slow = _slow + 1 if slow else 0
	_fast = _fast + 1 if fast and not slow else 0
	var cur := GraphicsSettings.effective_scale()
	var top := GraphicsSettings.chosen_scale()
	if _since_change < COOLDOWN:
		return
	if _slow >= SLOW_WINDOWS and cur > MIN_SCALE + 0.001:
		_set_scale(maxf(cur - STEP, MIN_SCALE), "slow: %.1f ms per frame, GPU %.1f ms (budget %.1f ms)" % [avg * 1000.0, gpu, budget * 1000.0])
		_since_drop = 0.0
	elif _fast >= (FAST_WINDOWS if gpu > 0.0 else FAST_WINDOWS_NO_GPU) and cur < top - 0.001 and _since_drop >= RISE_WAIT:
		_set_scale(minf(cur + STEP, top), "room: %.1f ms per frame, GPU %.1f ms" % [avg * 1000.0, gpu])


func _reset_windows_keep_counts() -> void:
	_acc = 0.0
	_frames = 0
	_gpu_acc = 0.0


func _set_scale(s: float, reason: String) -> void:
	GraphicsSettings.auto_scale = snappedf(s, 0.01)
	GraphicsSettings.apply_viewport()
	_since_change = 0.0
	_slow = 0
	_fast = 0
	changes += 1
	last_reason = reason
