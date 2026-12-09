// Ground of the Swiss Alps world: the body is alpine_terrain.gdshaderinc (shared with
// horizon_terrain.gdshader, the far land beyond the loaded sectors).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://materials/world/alpine_terrain.gdshaderinc"
