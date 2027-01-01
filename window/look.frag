#version 440
// The reader's page pass, one function for both page surfaces: the color look (Mihon v0.21.3) is saturation (grayscale,
// vibrance), invert, brightness gain, then the color filter in its blend. PageLook.qml runs it on each page image of the
// QML page view, with the strip's wide pages and Auto levels; the native surface (native/src/looknode.h) runs the same
// file as its page material, and does those two as it decodes. Reader.lookColor is this in JS, for the reader's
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
    float op;      // Reader.WIDE_OPS: 1 rotate clockwise, 2 the other way, 3 halves stacked right one first, 4 left first
    float levelGain, levelBase;   // Auto levels: gain * color + base
};
layout(binding = 1) uniform sampler2D source;
void main() {
    // The item has the shape the page shows in; each pixel reads the page where op says.
    vec2 t = qt_TexCoord0, uv = t;
    int o = int(op + 0.5);
    if (o == 1) uv = vec2(t.y, 1.0 - t.x);
    else if (o == 2) uv = vec2(1.0 - t.y, t.x);
    else if (o == 3 || o == 4) uv = vec2(t.x * 0.5 + ((t.y < 0.5) == (o == 3) ? 0.5 : 0.0), fract(t.y * 2.0));
    vec4 p = texture(source, uv);
    vec3 d = p.a > 0.0 ? p.rgb / p.a : vec3(0.0);
    d = clamp(d * levelGain + levelBase, 0.0, 1.0);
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
