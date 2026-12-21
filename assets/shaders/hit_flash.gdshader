shader_type canvas_item;

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(2.2, 2.2, 2.2, 1.0);

void fragment() {
	vec4 base_col = COLOR;
	base_col.rgb = mix(base_col.rgb, flash_color.rgb, flash_amount);
	COLOR = base_col;
}
