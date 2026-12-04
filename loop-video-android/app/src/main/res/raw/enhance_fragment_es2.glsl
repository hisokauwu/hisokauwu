#version 100
// Reframe + enhance, one pass:
//  1. centre-crop the input to the screen's aspect ratio (uCrop),
//  2. upscale with Catmull-Rom bicubic (sharper than the GPU's bilinear),
//  3. contrast-adaptive sharpening: strong on soft detail, weak on edges that are already
//     crisp, then clamped to the local min/max so it never creates halos.
precision highp float;

uniform sampler2D uTexSampler;
uniform vec2 uInputSize;   // input frame size in pixels
uniform vec4 uCrop;        // xy = crop origin, zw = crop size (both in 0..1 texture units)
uniform float uSharpness;  // 0 = off, ~1 = strong
varying vec2 vTexSamplingCoord;

// Catmull-Rom bicubic using 9 bilinear taps (input textures use GL_LINEAR filtering).
vec3 sampleBicubic(vec2 uv) {
  vec2 samplePos = uv * uInputSize;
  vec2 texPos1 = floor(samplePos - 0.5) + 0.5;
  vec2 f = samplePos - texPos1;

  vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
  vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
  vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
  vec2 w3 = f * f * (-0.5 + 0.5 * f);

  vec2 w12 = w1 + w2;
  vec2 offset12 = w2 / w12;

  vec2 p0 = (texPos1 - 1.0) / uInputSize;
  vec2 p3 = (texPos1 + 2.0) / uInputSize;
  vec2 p12 = (texPos1 + offset12) / uInputSize;

  vec3 r = vec3(0.0);
  r += texture2D(uTexSampler, vec2(p0.x,  p0.y)).rgb  * w0.x  * w0.y;
  r += texture2D(uTexSampler, vec2(p12.x, p0.y)).rgb  * w12.x * w0.y;
  r += texture2D(uTexSampler, vec2(p3.x,  p0.y)).rgb  * w3.x  * w0.y;
  r += texture2D(uTexSampler, vec2(p0.x,  p12.y)).rgb * w0.x  * w12.y;
  r += texture2D(uTexSampler, vec2(p12.x, p12.y)).rgb * w12.x * w12.y;
  r += texture2D(uTexSampler, vec2(p3.x,  p12.y)).rgb * w3.x  * w12.y;
  r += texture2D(uTexSampler, vec2(p0.x,  p3.y)).rgb  * w0.x  * w3.y;
  r += texture2D(uTexSampler, vec2(p12.x, p3.y)).rgb  * w12.x * w3.y;
  r += texture2D(uTexSampler, vec2(p3.x,  p3.y)).rgb  * w3.x  * w3.y;
  return r;
}

void main() {
  vec2 uv = uCrop.xy + vTexSamplingCoord * uCrop.zw;
  vec3 c = sampleBicubic(uv);

  vec2 t = 1.0 / uInputSize;
  vec3 n = texture2D(uTexSampler, uv + vec2(0.0, -t.y)).rgb;
  vec3 s = texture2D(uTexSampler, uv + vec2(0.0,  t.y)).rgb;
  vec3 e = texture2D(uTexSampler, uv + vec2( t.x, 0.0)).rgb;
  vec3 w = texture2D(uTexSampler, uv + vec2(-t.x, 0.0)).rgb;

  vec3 mn = min(c, min(min(n, s), min(e, w)));
  vec3 mx = max(c, max(max(n, s), max(e, w)));

  // Adaptive amount (as in contrast-adaptive sharpening): less where contrast is already high.
  vec3 amount = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, vec3(0.0001)), 0.0, 1.0));
  vec3 detail = c - 0.25 * (n + s + e + w);
  vec3 result = c + detail * amount * (2.0 * uSharpness);

  gl_FragColor = vec4(clamp(result, mn, mx), 1.0); // anti-ringing: stay within local range
}
