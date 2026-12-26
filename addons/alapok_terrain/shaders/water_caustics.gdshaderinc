// cf582: a víz alatti meder fényhálója (kausztika): a terep shadere rajzolja a víz alatti
// talajra, így felülről (a vízen át) és víz alól is ugyanott látszik.
// (a lebegő origó eltolása: water_uv_off.xy * 22.2 - a world.gd water_uv_off-ja)

float water_caustics(vec2 p, float t) {
	vec2 q = p * 1.6;
	float c = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 o = q + vec2(sin(q.y * 1.3 + t * 0.9), cos(q.x * 1.1 - t * 0.7)) * 0.55;
		float a = abs(sin(o.x * 2.1 + t * 0.6) + sin(o.y * 2.3 - t * 0.5) + sin((o.x + o.y) * 1.7 + t * 0.4));
		c += pow(clamp(1.0 - a * 0.42, 0.0, 1.0), 4.0);
		q = q * 1.7 + vec2(3.1, 1.7);
	}
	return c;
}
