#version 440
// Sharpen: the pixel plus its difference from the four neighbors, times
// the strength (an unsharp mask of one pixel's radius). Strength 0 is the
// pixel itself. Rebuild: qsb --qt6 -o sharpen.frag.qsb sharpen.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 texel;
    float amount;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec4 c = texture(source, qt_TexCoord0);
    vec4 n = texture(source, qt_TexCoord0 + vec2(texel.x, 0.0))
           + texture(source, qt_TexCoord0 - vec2(texel.x, 0.0))
           + texture(source, qt_TexCoord0 + vec2(0.0, texel.y))
           + texture(source, qt_TexCoord0 - vec2(0.0, texel.y));
    // n.a counts the opaque neighbors: the transparent ones, outside the page, add no halo.
    vec3 rgb = c.rgb + amount * (c.rgb * n.a - n.rgb * c.a);
    fragColor = vec4(clamp(rgb, 0.0, c.a), c.a) * qt_Opacity;
}
