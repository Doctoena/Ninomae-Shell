#version 440

// A group's rects flowing into each other. Every rect runs this over its own reach, and each pixel is drawn by exactly
// one of them, the one it belongs to

layout(location = 0) in vec2 pixel; // In the frame the rects are in. k_plain: in the middle, see blobrect.cpp
layout(location = 0) out vec4 fragColor;

// Loops run to this constant and stop at `n`, rather than to the uniform: a stale or bad count can't send the GPU into
// a long loop or past an array (that hung Intel's i915 driver, "preemption time out"). k_maxRects in blobmaterial.hpp
const int MAX_RECTS = 8;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float smoothing;
    int count;
    int self; // Which of the rects is drawing
    vec4 color;
    vec4 rects[4 * MAX_RECTS]; // BlobRectData
};

// r = (top right, bottom right, bottom left, top left)
float roundedBox(vec2 p, vec2 halfSize, vec4 r) {
    r.xy = (p.x > 0.0) ? r.xy : r.wz;
    r.x = (p.y > 0.0) ? r.y : r.x;
    vec2 q = abs(p) - halfSize + r.x;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
}

// Circular smooth minimum: the join is a true arc of radius k, tangent to both. It differs from min(a, b) only where
// both are under k, and is never more
float smoothMin(float a, float b, float k) {
    return max(k, min(a, b)) - length(max(vec2(k) - vec2(a, b), vec2(0.0)));
}

void main() {
    if (pixel.x > 1e8) { // The middle: plain fill, and this rect's own
        fragColor = vec4(color.rgb, 1.0) * qt_Opacity;
        return;
    }

    int n = clamp(count, 0, MAX_RECTS);
    float d[MAX_RECTS];
    float merged = 1e10;
    // Who draws a pixel is decided by fixed keys, never by which rect is nearer: joined drawers live in different
    // nodes, each in its own frame, and their distances disagree by a fraction of a pixel, so a split by distance came
    // out differently in each and showed as a line or a step. Inside: a rect that doesn't yield first (the launcher
    // draws all of itself). Outside them all, in a join's curve: a yielding one first (the panel draws its side and its
    // curve). Then the oldest. The only split left is the launcher's own edge
    int insideOwner = -2;
    float insideKey = 1e30;
    int outsideOwner = -2;
    float outsideKey = 1e30;
    for (int i = 0; i < MAX_RECTS; i++) {
        if (i >= n) break;
        vec4 box = rects[i * 4];         // Centre, half size
        vec4 inv = rects[i * 4 + 1];     // Inverse deformation (xx, xy, yy), smallest eigenvalue
        vec4 bound = rects[i * 4 + 2];   // Half size of the box round it, serial, yields
        vec2 p = pixel - box.xy;
        vec2 reach = bound.xy + vec2(smoothing * 1.5);
        if (abs(p.x) > reach.x || abs(p.y) > reach.y) { // Nowhere near
            d[i] = 1e10;
            continue;
        }
        p = vec2(inv.x * p.x + inv.y * p.y, inv.y * p.x + inv.z * p.y);
        float di = roundedBox(p, box.zw, rects[i * 4 + 3]) * max(inv.w, 0.01);
        d[i] = di;
        merged = min(merged, di);

        // Not at 0: edges sit on round numbers, so at some scales pixels lie exactly on one, and the rects, each with its
        // own rounding error, disagreed whether that's inside. Nobody drew those pixels
        bool inside = di < -0.013;
        float key = bound.z + ((inside == (bound.w > 0.5)) ? 8388608.0 : 0.0); // The serial, 2^23 back where it gives way
        if (inside && key < insideKey) {
            insideKey = key;
            insideOwner = i;
        } else if (!inside && di < smoothing && key < outsideKey) {
            outsideKey = key;
            outsideOwner = i;
        }
    }

    // The joins, pair by pair. Only where both are within reach does one change anything
    for (int i = 0; i < MAX_RECTS; i++) {
        if (i >= n) break;
        if (d[i] >= smoothing)
            continue;
        for (int j = i + 1; j < MAX_RECTS; j++) {
            if (j >= n) break;
            if (d[j] < smoothing)
                merged = min(merged, smoothMin(d[i], d[j], smoothing));
        }
    }

    // Derivatives before any discard: after it the pixel's neighbours may be gone, which GLSL leaves undefined (and
    // drivers handle badly)
    float blur = fwidth(merged);

    // Every rect works out the same shape and the same owner, so where they overlap nothing is drawn twice: with a
    // see-through fill a second pass showed as a darker band (where a drawer meets the bar). Inside a join's curve a
    // rect within reach owns the pixel, so it has no gaps. A pixel nobody owns is beyond every rect's reach, where the
    // fill is fully transparent
    if ((insideOwner >= 0 ? insideOwner : outsideOwner) != self)
        discard;

    float alpha = 1.0 - smoothstep(-blur, blur, merged);
    fragColor = vec4(color.rgb * alpha, alpha) * qt_Opacity;
}
