shader_type canvas_item;

// Compose the original pale-backed art without rewriting it.
float pale_at(vec3 ink) {
	float dark = min(ink.r, min(ink.g, ink.b));
	float light = max(ink.r, max(ink.g, ink.b));
	return smoothstep(0.885, 0.945, dark) * (1.0 - smoothstep(0.025, 0.065, light - dark));
}

void fragment() {
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0);
	vec2 dy = vec2(0, TEXTURE_PIXEL_SIZE.y);
	float matte = pale_at(texture(TEXTURE, UV).rgb);
	float edge = max(max(pale_at(texture(TEXTURE, UV + dx).rgb), pale_at(texture(TEXTURE, UV - dx).rgb)), max(pale_at(texture(TEXTURE, UV + dy).rgb), pale_at(texture(TEXTURE, UV - dy).rgb)));
	COLOR.rgb *= 1.0 - edge * 0.32;
	COLOR.a *= (1.0 - matte) * (1.0 - edge * 0.60);
}