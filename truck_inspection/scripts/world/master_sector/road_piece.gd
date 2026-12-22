## The part of a RoadPath that one streaming sector builds: a copy of the parent road's rows
## r0..r1 (s re-based to start at 0), its profile and its spans. The road builders (asphalt and
## markings, collision, bridges, tunnels, guardrails, median barrier) only read rows, so a piece
## builds exactly the parent's surface; neighbouring pieces share their end row, so the road is
## continuous across sector borders. Pieces never end inside a bridge; a tunnel is cut at the
## sector borders like the open road (its portal blocks only at the real portals).
class_name RoadPiece
extends RoadPath

var parent_road: RoadPath
var first_row := 0
var last_row := 0
var s_offset := 0.0 ## parent s of this piece's s = 0


static func cut(road: RoadPath, r0: int, r1: int, index: int) -> RoadPiece:
	var p := RoadPiece.new()
	p.parent_road = road
	p.first_row = r0
	p.last_row = r1
	p.id = "%s~%d" % [road.id, index]
	p.display_name = road.display_name
	p.profile = road.profile
	p.depth_offset = road.depth_offset
	p.auto_signs = false
	p.s_offset = road.row_s[r0]
	p.length = road.row_s[r1] - road.row_s[r0]
	p.row_s = road.row_s.slice(r0, r1 + 1)
	for i in p.row_s.size():
		p.row_s[i] -= p.s_offset
	p.row_pos = road.row_pos.slice(r0, r1 + 1)
	p.row_tan = road.row_tan.slice(r0, r1 + 1)
	p.row_right = road.row_right.slice(r0, r1 + 1)
	p.row_up = road.row_up.slice(r0, r1 + 1)
	p.row_bank = road.row_bank.slice(r0, r1 + 1)
	p.row_curv = road.row_curv.slice(r0, r1 + 1)
	p.row_flags = road.row_flags.slice(r0, r1 + 1)
	p.row_ground = road.row_ground.slice(r0, r1 + 1)
	for sp in road.spans:
		var q: Dictionary = sp.duplicate()
		q["from"] = float(sp["from"]) - p.s_offset
		q["to"] = float(sp["to"]) - p.s_offset
		p.spans.append(q)
	p.start_point = Vector2(p.row_pos[0].x, p.row_pos[0].z)
	p.end_point = Vector2(p.row_pos[p.row_pos.size() - 1].x, p.row_pos[p.row_pos.size() - 1].z)
	return p


## The alignment queries go to the parent (s shifted).
func eval_xz(s: float) -> Array:
	return parent_road.eval_xz(s + s_offset)


func height_at(s: float) -> float:
	return parent_road.height_at(s + s_offset)
