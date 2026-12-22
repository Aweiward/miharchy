#version 440
// The reader's color look, one function for both page surfaces (Mihon v0.21.3): saturation (grayscale, vibrance), invert,
// brightness gain, then the color filter in its blend. ReaderView runs it over the QML page view; the native surface
// (native/src/pagesurface.cpp) runs the same file as its page material. Reader.lookColor is this in JS, for the reader's
// background. Rebuild: qsb --qt6 -o look.frag.qsb look.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float sat;     // 1: as it is; 0: Mihon's grayscale; above 1: vibrance
    float invert;  // 1: inverted, after the saturation
    float gain;    // 1 + brightness: below 1 Mihon's black overlay, above 1 brighter
    vec4 tint;     // the color filter, not premultiplied
    float mode;    // 0 none, then Reader.BLEND_MODES from 1
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec4 p = texture(source, qt_TexCoord0);
    vec3 d = p.a > 0.0 ? p.rgb / p.a : vec3(0.0);
    d = mix(vec3(dot(d, vec3(0.213, 0.715, 0.072))), d, sat);   // Android's ColorMatrix.setSaturation weights
    d = clamp(d, 0.0, 1.0);
    d = mix(d, 1.0 - d, invert);
    d = clamp(d * gain, 0.0, 1.0);
    vec3 c = tint.rgb;
    int m = int(mode + 0.5);
    if (m == 2) d = d * c * tint.a;   // Mihon's Multiply is Skia's Modulate: the premultiplied color times the page
    else if (m != 0) {
        vec3 b = m == 1 ? c
               : m == 3 ? d + c - d * c
               : m == 4 ? mix(2.0 * d * c, 1.0 - 2.0 * (1.0 - d) * (1.0 - c), step(vec3(0.5 + 1.0 / 1024.0), d))
               : m == 5 ? max(d, c)
               : min(d, c);
        d = mix(d, b, tint.a);
    }
    fragColor = vec4(d * p.a, p.a) * qt_Opacity;
}
