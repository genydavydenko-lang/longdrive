// The ground soaking up rain (Terrain.set_wet): it goes a dark, wet brown - in patches that spread
// and join as it soaks, and dry out the same way - steep rock less. Needs tn() (the shading noise).
uniform float rain_wet = 0.0;   // 0 dry .. 1 soaked through

void rain_soak(vec2 wp, float up, inout vec3 col, inout float rough, inout float spec) {
	if (rain_wet <= 0.0) {
		return;
	}
	float n = tn(wp / 9.0, 141) * 0.6 + tn(wp / 1.7, 142) * 0.4;
	float w = smoothstep(n * 0.45, n * 0.45 + 0.55, rain_wet) * mix(0.45, 1.0, smoothstep(0.55, 0.85, up));
	float lum = dot(col, vec3(0.333));
	vec3 soaked = vec3(0.112, 0.053, 0.019) * clamp(lum / 0.24, 0.5, 1.4);   // (its light and dark kept)
	col = mix(col, soaked, w * 0.92);
	rough = mix(rough, 0.82, w);   // (little sheen: the blue sky in it turned the brown mauve)
	spec = mix(spec, 0.12, w);
}
