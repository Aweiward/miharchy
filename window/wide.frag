#version 440
// A wide page in the QML strip (Mihon's webtoon rotate and split): the item has the shape the page shows in, and each
// pixel reads the page where Reader.WIDE_OPS says. The native surface turns the pixels as it decodes them instead.
// Rebuild: qsb --qt6 -o wide.frag.qsb wide.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float op;   // 1 rotate clockwise, 2 the other way, 3 halves stacked right one first, 4 left one first
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 t = qt_TexCoord0;
    int o = int(op + 0.5);
    vec2 uv = t;
    if (o == 1) uv = vec2(t.y, 1.0 - t.x);
    else if (o == 2) uv = vec2(1.0 - t.y, t.x);
    else if (o == 3 || o == 4) {
        bool top = t.y < 0.5;
        bool right = o == 3 ? top : !top;
        uv = vec2(t.x * 0.5 + (right ? 0.5 : 0.0), fract(t.y * 2.0));
    }
    fragColor = texture(source, uv) * qt_Opacity;
}
