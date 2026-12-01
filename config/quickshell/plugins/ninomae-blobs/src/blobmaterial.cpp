#include "blobmaterial.hpp"

#include <cstring>

namespace ninomae::blobs {

using Qt::StringLiterals::operator""_s;

namespace {

// blob.frag's uniform block
constexpr int k_opacityAt = 64;
constexpr int k_uniformsAt = 68;
constexpr int k_colorAt = 80;
constexpr int k_rectsAt = 96;
constexpr int k_size = k_rectsAt + k_maxRects * int(sizeof(BlobRectData));

class BlobShader : public QSGMaterialShader {
public:
    BlobShader() {
        setShaderFileName(VertexStage, u":/shaders/blob.vert.qsb"_s);
        setShaderFileName(FragmentStage, u":/shaders/blob.frag.qsb"_s);
    }

    bool updateUniformData(RenderState& state, QSGMaterial* newMaterial, QSGMaterial* oldMaterial) override {
        Q_UNUSED(oldMaterial);
        const auto* material = static_cast<BlobMaterial*>(newMaterial);
        char* buf = state.uniformData()->data();
        Q_ASSERT(state.uniformData()->size() >= k_size);

        if (state.isMatrixDirty())
            memcpy(buf, state.combinedMatrix().constData(), 64);
        if (state.isOpacityDirty()) {
            const float opacity = state.opacity();
            memcpy(buf + k_opacityAt, &opacity, sizeof(opacity));
        }
        memcpy(buf + k_uniformsAt, &material->uniforms, k_colorAt - k_uniformsAt);
        memcpy(buf + k_colorAt, material->uniforms.color.data(), sizeof(material->uniforms.color));
        memcpy(buf + k_rectsAt, material->rects.data(), size_t(material->uniforms.count) * sizeof(BlobRectData));
        return true;
    }
};

} // namespace

BlobMaterial::BlobMaterial() {
    setFlag(Blending);
}

QSGMaterialType* BlobMaterial::type() const {
    static QSGMaterialType s_type;
    return &s_type;
}

QSGMaterialShader* BlobMaterial::createShader(QSGRendererInterface::RenderMode mode) const {
    Q_UNUSED(mode);
    return new BlobShader;
}

int BlobMaterial::compare(const QSGMaterial* other) const { // No two alike: each rect has its own place in the group
    return this < other ? -1 : this > other ? 1 : 0;
}

} // namespace ninomae::blobs
