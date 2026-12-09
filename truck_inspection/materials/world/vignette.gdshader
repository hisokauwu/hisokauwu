// A subtle vignette (PostProcess): the corners of the screen slightly darker. Drawn as one
// full-screen rectangle over the 3D picture and under the HUD; alpha blending only, no texture
// read (cheap on the phone). strength: darkening right in the corners.
shader_type canvas_item;

uniform float strength = 0.2;

void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	uv.x *= 1.25; // a wide screen: the ellipse follows it a little
	float d = length(uv);
	COLOR = vec4(0.0, 0.0, 0.0, strength * smoothstep(0.32, 0.8, d));
}
