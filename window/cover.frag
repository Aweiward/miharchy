#version 440
// A cover with round corners: the part of the image its crop shows, cut by
// the distance to a rounded box, smooth over one device pixel.
// Rebuild: qsb --qt6 -o cover.frag.qsb cover.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 box;
    vec2 span;
    float radius;
    float dpr;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 at = qt_TexCoord0 - 0.5;
    vec2 q = abs(at * box) - box * 0.5 + radius;
    float outside = length(max(q, 0.0)) - radius;
    float cover = clamp(0.5 - outside * dpr, 0.0, 1.0);
    fragColor = texture(source, at * span + 0.5) * cover * qt_Opacity;
}
