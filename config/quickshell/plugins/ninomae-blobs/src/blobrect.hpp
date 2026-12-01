#pragma once

#include <qelapsedtimer.h>
#include <qmatrix4x4.h>
#include <qquickitem.h>

#include "blobgroup.hpp"
#include "blobmaterial.hpp"

namespace ninomae::blobs {

// A rounded rect that flows into the others in its group, and squashes and stretches like jelly as it moves
class BlobRect : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(ninomae::blobs::BlobGroup* group READ group WRITE setGroup NOTIFY groupChanged)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY radiusChanged)
    // Where its inside overlaps another rect's, the other one draws (a drawer joining another drawer's group)
    Q_PROPERTY(bool yields READ yields WRITE setYields NOTIFY yieldsChanged)
    // How far it stretches for how fast it moves (0: never), and the spring that brings it back
    Q_PROPERTY(qreal deformScale MEMBER m_deformScale NOTIFY deformScaleChanged)
    Q_PROPERTY(qreal stiffness MEMBER m_stiffness NOTIFY stiffnessChanged)
    Q_PROPERTY(qreal damping MEMBER m_damping NOTIFY dampingChanged)
    // The deformation, about the item's centre: what's on the rect takes it as its transform
    Q_PROPERTY(QMatrix4x4 deformMatrix READ deformMatrix NOTIFY deformMatrixChanged)

public:
    explicit BlobRect(QQuickItem* parent = nullptr);
    ~BlobRect() override;

    [[nodiscard]] BlobGroup* group() const { return m_group; }
    void setGroup(BlobGroup* group);
    void groupGone(); // The group is being destroyed

    [[nodiscard]] qreal radius() const { return m_radius; }
    void setRadius(qreal radius);

    [[nodiscard]] bool yields() const { return m_yields; }
    void setYields(bool yields);

    [[nodiscard]] QMatrix4x4 deformMatrix() const { return m_deformMatrix; }

    void advance(); // A frame's worth of jelly (BlobGroup::advance)

signals:
    void groupChanged();
    void radiusChanged();
    void yieldsChanged();
    void deformScaleChanged();
    void stiffnessChanged();
    void dampingChanged();
    void deformMatrixChanged();

protected:
    void componentComplete() override;
    void geometryChange(const QRectF& newGeometry, const QRectF& oldGeometry) override;
    void itemChange(ItemChange change, const ItemChangeData& data) override;
    void updatePolish() override;
    QSGNode* updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData* data) override;

private:
    // A symmetric 2x2 matrix
    struct Sym2 {
        float xx = 1, xy = 0, yy = 1;
    };

    // Positions are worked out in the parent's frame, never the scene's: see toFrame in the .cpp
    [[nodiscard]] const QQuickItem* frame() const { return parentItem(); }
    [[nodiscard]] QPointF toFrame(const QQuickItem* frame, QPointF local) const;
    [[nodiscard]] QRectF reach(float smoothing) const; // Everything it can draw on, in its own coordinates
    [[nodiscard]] QRectF reachIn(const QQuickItem* frame, float smoothing) const;
    [[nodiscard]] BlobRectData dataIn(const QQuickItem* frame) const;

    void collectRects(float smoothing);
    void squareCorners(float smoothing);
    void findMiddle();
    void rest();
    void updateDeformMatrix();

    BlobGroup* m_group = nullptr;
    qreal m_radius = 0;
    bool m_yields = false;
    quint32 m_serial = 0; // Creation order, for who draws a shared pixel (blob.frag)

    // The jelly: the deformation, how fast it's changing, and what it was last measured from
    qreal m_deformScale = 0.0005;
    qreal m_stiffness = 200;
    qreal m_damping = 16;
    Sym2 m_deform;
    Sym2 m_deformSpeed{ 0, 0, 0 };
    QMatrix4x4 m_deformMatrix;
    QElapsedTimer m_sinceLast;
    QPointF m_lastPos;
    bool m_hasLastPos = false;
    bool m_moving = false;

    // Worked out in updatePolish, for updatePaintNode
    QRectF m_reach; // In its own coordinates
    QRectF m_reachInFrame;
    QRectF m_middle; // The part that's plain fill, in its own coordinates. Empty: none
    std::array<BlobRectData, k_maxRects> m_rects{};
    int m_count = 0;
    int m_self = -1;
    // Its geometry then. Changes are measured against this rather than the previous frame, so an easing's tail, a
    // fraction of a pixel a frame, still adds up to a repaint
    QRectF m_drawnGeometry;
};

} // namespace ninomae::blobs
