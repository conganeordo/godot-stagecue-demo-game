shader_type canvas_item;

// Keep a legible subtitle band without darkening the whole frame edge.
void fragment() {
	float lift = 1.0 - smoothstep(0.19, 0.46, abs(UV.x - 0.5));
	COLOR.a *= mix(0.23, 1.0, lift);
}
