#version 440
// The native surface's vertex shader for look.frag (a QML ShaderEffect brings its own).
// Rebuild: qsb --qt6 -b -o look.vert.qsb look.vert (-b: the scene graph batches a material's vertices).
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float sat;
    float invert;
    float gain;
    vec4 tint;
    float mode;
    float op;
    float levelGain;
    float levelBase;
};
void main() {
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * qt_Vertex;
}
