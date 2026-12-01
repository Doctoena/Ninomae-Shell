#version 440

layout(location = 0) in vec4 vertex;
layout(location = 1) in vec2 framePos;

layout(location = 0) out vec2 pixel;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float smoothing;
    int count;
    int self;
    vec4 color;
    vec4 rects[32];
};

void main() {
    gl_Position = qt_Matrix * vertex;
    pixel = framePos;
}
