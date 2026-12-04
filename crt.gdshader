shader_type canvas_item;

uniform float scanline_strength : hint_range(0.0, 0.4) = 0.14;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    vec2 uv = UV;
    vec2 centered = uv * 2.0 - 1.0;
    float dist = length(centered);

    // Сканлайны как полупрозрачное наложение
    float scan = (sin(uv.y * 540.0) * 0.5 + 0.5) * scanline_strength;
    // Виньетка по краям монитора
    float vig = smoothstep(0.6, 1.45, dist) * 0.35;

    vec4 base = vec4(0.0, 0.0, 0.0, clamp(scan + vig, 0.0, 0.75));
    vec4 flash = vec4(1.0, 1.0, 1.0, clamp(flash_amount, 0.0, 1.0));
    COLOR = mix(base, flash, clamp(flash_amount, 0.0, 1.0));
}
