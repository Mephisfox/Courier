shader_type canvas_item;

uniform bool acting = false;
uniform bool targeted = false;
uniform bool flashing = false;
uniform bool defeated = false;

void fragment() {
	// Distances use the SVG's 218 by 462 unit frame.
	vec2 p = UV * vec2(218.0, 462.0);
	vec2 edge = min(p, vec2(218.0, 462.0) - p);
	vec3 card = mix(vec3(0.969, 0.961, 0.937), vec3(0.910, 0.894, 0.859), UV.y);
	card = mix(vec3(0.671, 0.651, 0.612), card, smoothstep(2.0, 3.0, min(edge.x, edge.y)));
	if (defeated) {
		card = mix(card, vec3(0.64, 0.62, 0.59), 0.45);
	}
	if (flashing) {
		card = mix(card, vec3(1.0, 0.88, 0.69), 0.28);
	}
	if (acting || targeted) {
		vec3 light = targeted ? vec3(0.48, 0.71, 0.83) : vec3(0.94, 0.78, 0.42);
		vec3 foot = targeted ? vec3(0.77, 0.91, 0.97) : vec3(1.0, 0.89, 0.64);
		float height = clamp((UV.y - 0.40) / 0.60, 0.0, 1.0);
		float strength = mix(0.0, 0.20, clamp(height / 0.50, 0.0, 1.0));
		strength += 0.31 * clamp((height - 0.50) / 0.37, 0.0, 1.0);
		strength += 0.31 * clamp((height - 0.87) / 0.13, 0.0, 1.0);
		vec3 shade = targeted ? vec3(0.21, 0.38, 0.51) : vec3(0.54, 0.41, 0.15);
		card = mix(card, mix(shade, light, height * height), strength);
		card = mix(card, foot, (1.0 - smoothstep(2.0, 3.0, edge.x)) * strength);
		card = mix(card, foot, 0.28 * exp(-edge.y * 0.12) * strength);
		if (p.y > 456.0) {
			card = edge.y < 3.0 ? foot : light * 0.50;
		}
	}
	COLOR = vec4(card, 1.0);
}
