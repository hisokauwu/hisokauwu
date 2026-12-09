// The far land beyond the loaded sectors (MasterHorizon, 10 Dec 2026): the alpine ground with a
// canopy over the forests beyond the far trees, the meadows' grass shading and the haze at the end.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#define HORIZON
#include "res://materials/world/alpine_terrain.gdshaderinc"
