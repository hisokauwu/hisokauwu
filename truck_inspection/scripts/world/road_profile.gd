## Cross-section and rules of one road class (highway, secondary road, …). A region creates its
## profiles once and shares them between roads; a new country can add its own (different widths,
## marking colours, speed limits) without touching the builders.
##
## Cross-section, from the centre line outwards (each side):
##   median / 2 (divided roads) | lanes_per_side × lane_width | shoulder (paved) | verge
##   (gravel/grass, drops verge_drop m)
##
## Classes (Valle Grande): highway = 2 + 2 lanes with a median and a concrete barrier; main = the
## wide two-lane trunk road; secondary = wider two-lane roads for trucks; rural = narrow lanes for
## village streets, mountain and river roads.
class_name RoadProfile
extends RefCounted

var name := "road"
var lanes_per_side := 1
var lane_width := 3.5
var median := 0.0 ## divided roads: paved median between the two directions (m, 0 = undivided)
var median_barrier := false ## a low concrete barrier along the middle of the median
var shoulder := 1.5 ## paved shoulder outside the edge line (m)
var verge_width := 5.0 ## unpaved strip from the paved edge to the terrain (m)
var verge_drop := 0.45 ## the verge falls this much from the paved edge to its outer border (m)
var speed_limit := 80 ## km/h, used by the speed signs and the tests
var design_speed := 90.0 ## km/h, used for superelevation
var max_bank := 0.05 ## superelevation (cross slope) on the tightest curves
var bank_radius := 300.0 ## curves this tight (m) get max_bank; wider curves get proportionally less
var line_width := 0.15 ## painted line width (m)
var dash_length := 4.5 ## centre-line dash (m)
var dash_gap := 7.5
var no_passing_radius := 450.0 ## curves tighter than this get a solid centre line
var center_color := Color(0.93, 0.93, 0.9) ## white centre line (most of South America and Europe)
var edge_color := Color(0.93, 0.93, 0.9)
var edge_inset := 0.15 ## centre of the white line along the outer asphalt edge, from that edge (m): its outer border 5 cm inside the asphalt
var edge_width := 0.2 ## its width (European roads: 0.15-0.30 m)
var guardrail_fill := 2.5 ## guardrails where the road is this high above the natural ground (m)
var guardrail_curve_radius := 0.0 ## and on the outside of curves tighter than this (0 = never)
var delineator_spacing := 50.0 ## white roadside posts (0 = none)


func paved_half_width() -> float:
	return median * 0.5 + lanes_per_side * lane_width + shoulder


func footprint_half_width() -> float:
	return paved_half_width() + verge_width


## Lateral offset (m, + = right of the centre line) of the centre of a lane. lane 0 is the lane
## next to the centre line (or the median), dir +1 = traffic in the road's +s direction
## (right-hand traffic).
func lane_offset(lane := 0, dir := 1) -> float:
	return dir * (median * 0.5 + (lane + 0.5) * lane_width)


## Centre of the outer (slow, truck) lane for traffic in direction dir: where the truck drives.
func drive_lane(dir := 1) -> float:
	return lane_offset(lanes_per_side - 1, dir)


## Lateral offset of the inner edge of the carriageway (the median's edge line), each side.
func median_edge() -> float:
	return median * 0.5


## Divided highway: two 3.65 m lanes each way, a 1.2 m median with a concrete barrier, 3 m hard
## shoulders (room for a stopped truck).
static func highway() -> RoadProfile:
	var p := RoadProfile.new()
	p.name = "highway"
	p.lanes_per_side = 2
	p.lane_width = 3.65
	p.median = 1.2
	p.median_barrier = true
	p.shoulder = 3.0
	p.verge_width = 5.0
	p.speed_limit = 90
	p.design_speed = 100.0
	p.max_bank = 0.05
	p.bank_radius = 350.0
	p.dash_length = 4.5
	p.dash_gap = 7.5
	p.no_passing_radius = 500.0
	p.guardrail_fill = 2.5
	p.guardrail_curve_radius = 320.0
	p.delineator_spacing = 50.0
	return p


## Wide two-lane trunk road (the former highway cross-section): 3.65 m lanes, 2.5 m shoulders.
static func main_road() -> RoadProfile:
	var p := RoadProfile.new()
	p.name = "main"
	p.lanes_per_side = 1
	p.lane_width = 3.65
	p.shoulder = 2.5
	p.verge_width = 5.0
	p.speed_limit = 90
	p.design_speed = 100.0
	p.max_bank = 0.05
	p.bank_radius = 350.0
	p.dash_length = 4.5
	p.dash_gap = 7.5
	p.no_passing_radius = 500.0
	p.guardrail_fill = 2.5
	p.guardrail_curve_radius = 320.0
	p.delineator_spacing = 50.0
	return p


## Two-lane road for trucks: 4.35 m lanes, 0.4 m paved shoulders (9.5 m paved).
static func secondary() -> RoadProfile:
	var p := rural()
	p.name = "secondary"
	p.lane_width = 4.35 # edge line 0.4 m from the paved edge; paved width unchanged (9.5 m)
	p.shoulder = 0.4
	p.verge_width = 4.0
	return p


## Narrow two-lane road (village streets, mountain and river roads): 3.6 m lanes, 0.4 m
## shoulders (8.0 m paved, the width of the former secondary cross-section).
static func rural() -> RoadProfile:
	var p := RoadProfile.new()
	p.name = "rural"
	p.lanes_per_side = 1
	p.lane_width = 3.6 # edge line 0.4 m from the paved edge; paved width unchanged (8.0 m)
	p.shoulder = 0.4
	p.verge_width = 4.0
	p.speed_limit = 60
	p.design_speed = 60.0
	p.max_bank = 0.04
	p.bank_radius = 120.0
	p.line_width = 0.12
	p.dash_length = 3.0
	p.dash_gap = 6.0
	p.no_passing_radius = 200.0
	p.guardrail_fill = 3.0
	p.guardrail_curve_radius = 0.0
	p.delineator_spacing = 0.0
	return p
