#pragma once

#include <qcolor.h>
#include <qsgmaterial.h>
#include <qsgmaterialshader.h>

#include <array>

namespace ninomae::blobs {

// The most rects a drawer can flow into (the bar, the launcher and its panels are four). blob.frag's MAX_RECTS
inline constexpr int k_maxRects = 8;

// A rect as the shader takes it: 4 vec4s, so this is copied straight into the uniforms
struct BlobRectData {
    float cx = 0, cy = 0, hw = 0, hh = 0; // Centre and half size, undeformed
    // Inverse of its deformation, a symmetric 2x2 matrix, and that matrix's smallest eigenvalue (by how much it can
    // shorten a distance)
    float inv00 = 1, inv01 = 0, inv11 = 1, minEig = 1;
    // Half size of the box round the deformed rect. Who draws a pixel several rects reach: the serial (older first)
    // and whether it yields. The same in every rect's node, unlike their distances
    float boundX = 0, boundY = 0, serial = 0, yields = 0;
    std::array<float, 4> radius{}; // Top right, bottom right, bottom left, top left
};
static_assert(sizeof(BlobRectData) == 64);

// The start of the uniforms (std140), after the matrix and the opacity
struct BlobUniforms {
    float smoothing = 32;
    int count = 0;
    int self = -1; // Which of the rects this one is
    std::array<float, 4> color{};
};
static_assert(sizeof(BlobUniforms) == 28);

class BlobMaterial : public QSGMaterial {
public:
    BlobMaterial();
    [[nodiscard]] QSGMaterialType* type() const override;
    [[nodiscard]] QSGMaterialShader* createShader(QSGRendererInterface::RenderMode mode) const override;
    int compare(const QSGMaterial* other) const override;

    BlobUniforms uniforms;
    std::array<BlobRectData, k_maxRects> rects{};
};

} // namespace ninomae::blobs
