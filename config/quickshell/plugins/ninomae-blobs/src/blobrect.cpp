#include "blobrect.hpp"

#include <qsggeometry.h>
#include <qsgnode.h>

#include <algorithm>
#include <cmath>

namespace ninomae::blobs {

namespace {

constexpr float k_slow = 5.0f; // px/s: slower than this doesn't stretch it
constexpr float k_maxStretch = 0.35f;
constexpr float k_minRadius = 2.0f;

float smoothstep(float edge0, float edge1, float x) {
    const float t = std::clamp((x - edge0) / (edge1 - edge0), 0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t);
}

float distanceToBox(float px, float py, const BlobRectData& r) {
    const float dx = std::abs(px - r.cx) - r.hw;
    const float dy = std::abs(py - r.cy) - r.hh;
    const float outX = std::max(dx, 0.0f);
    const float outY = std::max(dy, 0.0f);
    return std::sqrt(outX * outX + outY * outY) + std::min(std::max(dx, dy), 0.0f);
}

// Which rect draws a pixel they're both inside: blob.frag's key, for insides
bool drawsInside(const BlobRectData& a, const BlobRectData& b) {
    return a.yields != b.yields ? a.yields < b.yields : a.serial < b.serial;
}

} // namespace

BlobRect::BlobRect(QQuickItem* parent)
    : QQuickItem(parent) {
    static quint32 s_nextSerial = 0;
    m_serial = s_nextSerial++ % (1u << 23); // Exact as a float, with blob.frag's 2^23 on top
    setFlag(ItemHasContents);
}

BlobRect::~BlobRect() {
    if (m_group)
        m_group->remove(this);
}

void BlobRect::setGroup(BlobGroup* group) {
    if (m_group == group)
        return;
    if (m_group && isComponentComplete())
        m_group->remove(this);
    m_group = group;
    if (m_group && isComponentComplete())
        m_group->add(this);
    update(); // Without a group there's nothing to draw
    emit groupChanged();
}

void BlobRect::groupGone() {
    m_group = nullptr;
    update();
    emit groupChanged();
}

void BlobRect::setRadius(qreal radius) {
    if (m_radius == radius)
        return;
    m_radius = radius;
    emit radiusChanged();
    if (m_group)
        m_group->markDirty();
}

void BlobRect::setYields(bool yields) {
    if (m_yields == yields)
        return;
    m_yields = yields;
    emit yieldsChanged();
    if (m_group)
        m_group->markDirty();
}

void BlobRect::componentComplete() {
    QQuickItem::componentComplete();
    if (m_group)
        m_group->add(this);
}

void BlobRect::geometryChange(const QRectF& newGeometry, const QRectF& oldGeometry) {
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    updateDeformMatrix();
    const QRectF& drawn = m_drawnGeometry;
    const auto moved = [](qreal a, qreal b) { return std::abs(a - b) > 0.5; };
    if (m_group && (drawn.isNull() || moved(newGeometry.x(), drawn.x()) || moved(newGeometry.y(), drawn.y())
            || moved(newGeometry.width(), drawn.width()) || moved(newGeometry.height(), drawn.height())))
        m_group->markDirty();
}

void BlobRect::itemChange(ItemChange change, const ItemChangeData& data) {
    QQuickItem::itemChange(change, data);
    // Shown, or put in another parent or window: where the rects are from each other may have changed meanwhile
    if (m_group && (change == ItemVisibleHasChanged || change == ItemSceneChange || change == ItemParentHasChanged))
        m_group->markDirty();
}

// ── The jelly ──────────────────────────────────────────────────────────────

void BlobRect::advance() {
    const QPointF pos = mapToScene(QPointF(width() / 2.0, height() / 2.0));
    if (!m_hasLastPos) {
        m_hasLastPos = true;
        m_lastPos = pos;
        m_sinceLast.start();
        return;
    }
    const float dt = static_cast<float>(m_sinceLast.restart()) / 1000.0f;
    const QPointF by = pos - m_lastPos;
    m_lastPos = pos;
    if (dt > 0.1f || dt < 0.001f) // It was away, or it's the same moment: no speed to go by
        return;

    const float speedX = static_cast<float>(by.x()) / dt;
    const float speedY = static_cast<float>(by.y()) / dt;
    const float speed = std::sqrt(speedX * speedX + speedY * speedY);
    if (!m_moving && speed < k_slow)
        return;
    m_moving = true;

    // Where the spring pulls to: stretched the way it's going, squashed across it
    Sym2 target;
    if (speed > k_slow) {
        const float stretch = 1.0f + std::min(speed * static_cast<float>(m_deformScale), k_maxStretch);
        const float squash = 1.0f / stretch;
        const float c = speedX / speed;
        const float s = speedY / speed;
        target = { stretch * (c * c) + squash * (s * s), (stretch - squash) * (c * s), stretch * (s * s) + squash * (c * c) };
    }

    // Underdamped spring on each component. Damping is integrated implicitly (the friction term uses the new
    // velocity, solved in closed form), so 1 / (1 + c*dt) stays in (0, 1) for any dt: an explicit -c*v*dt would flip
    // sign and add energy once c*dt > 1 (here dt > ~62 ms), and the deformation diverged on slow frames
    const auto stiffness = static_cast<float>(m_stiffness);
    const float friction = 1.0f / (1.0f + static_cast<float>(m_damping) * dt);
    const auto spring = [&](float& value, float& velocity, float to) {
        velocity = (velocity - stiffness * (value - to) * dt) * friction;
        value += velocity * dt;
    };
    spring(m_deform.xx, m_deformSpeed.xx, target.xx);
    spring(m_deform.xy, m_deformSpeed.xy, target.xy);
    spring(m_deform.yy, m_deformSpeed.yy, target.yy);
    updateDeformMatrix();
}

// Too little to see: at rest
void BlobRect::rest() {
    const float off = std::abs(m_deform.xx - 1.0f) + std::abs(m_deform.xy) + std::abs(m_deform.yy - 1.0f);
    const float speed = std::abs(m_deformSpeed.xx) + std::abs(m_deformSpeed.xy) + std::abs(m_deformSpeed.yy);
    if (off < 0.004f && speed < 0.05f) {
        m_deform = {};
        m_deformSpeed = { 0, 0, 0 };
        m_moving = false;
        updateDeformMatrix();
        return;
    }
    // Another frame, once this one is done
    QMetaObject::invokeMethod(this, [this] { if (m_moving && m_group) m_group->markDirty(); }, Qt::QueuedConnection);
}

void BlobRect::updateDeformMatrix() {
    const auto cx = static_cast<float>(width()) * 0.5f;
    const auto cy = static_cast<float>(height()) * 0.5f;
    QMatrix4x4 matrix;
    matrix.translate(cx, cy);
    matrix *= QMatrix4x4(m_deform.xx, m_deform.xy, 0, 0, m_deform.xy, m_deform.yy, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1);
    matrix.translate(-cx, -cy);
    if (m_deformMatrix == matrix)
        return;
    m_deformMatrix = matrix;
    emit deformMatrixChanged();
}

// ── Where everything is ────────────────────────────────────────────────────

// Positions go through the full mapping into the frame, never "top-left + size", and the frame is the rects' parent
// rather than the scene: the game launcher's drawer is the top drawer flipped (yScale -1) and its side menus grow
// sideways (rotation -90). In scene space rects of different sizes disagreed on where shared pixels are (flip), or had
// width and height swapped (rotation), which broke the joins. In the parent's frame every rect is transformed alike,
// so none of that applies. Without a parent, the scene is the frame
QPointF BlobRect::toFrame(const QQuickItem* frame, QPointF local) const {
    return frame ? mapToItem(frame, local) : mapToScene(local);
}

QRectF BlobRect::reach(float smoothing) const {
    const auto hw = static_cast<float>(width()) * 0.5f;
    const auto hh = static_cast<float>(height()) * 0.5f;
    // How far the deformation takes it past its own edges
    const float extraX = std::max(std::abs(m_deform.xx) * hw + std::abs(m_deform.xy) * hh - hw, 0.0f);
    const float extraY = std::max(std::abs(m_deform.xy) * hw + std::abs(m_deform.yy) * hh - hh, 0.0f);
    const qreal pad = smoothing + std::max(extraX, extraY);
    return { -pad, -pad, width() + 2 * pad, height() + 2 * pad };
}

QRectF BlobRect::reachIn(const QQuickItem* frame, float smoothing) const {
    const QRectF local = reach(smoothing);
    return frame ? mapRectToItem(frame, local) : mapRectToScene(local);
}

BlobRectData BlobRect::dataIn(const QQuickItem* frame) const {
    BlobRectData r;
    const QPointF centre = toFrame(frame, QPointF(width() / 2.0, height() / 2.0));
    r.cx = static_cast<float>(centre.x());
    r.cy = static_cast<float>(centre.y());
    r.hw = static_cast<float>(width() / 2.0);
    r.hh = static_cast<float>(height() / 2.0);
    r.radius.fill(std::min(static_cast<float>(m_radius), std::min(r.hw, r.hh)));

    const float det = m_deform.xx * m_deform.yy - m_deform.xy * m_deform.xy;
    const float invDet = std::abs(det) > 1e-6f ? 1.0f / det : 1.0f;
    r.inv00 = m_deform.yy * invDet;
    r.inv01 = -m_deform.xy * invDet;
    r.inv11 = m_deform.xx * invDet;
    const float halfSum = 0.5f * (m_deform.xx + m_deform.yy);
    const float halfDiff = 0.5f * (m_deform.xx - m_deform.yy);
    r.minEig = halfSum - std::sqrt(halfDiff * halfDiff + m_deform.xy * m_deform.xy);

    r.boundX = std::abs(m_deform.xx) * r.hw + std::abs(m_deform.xy) * r.hh;
    r.boundY = std::abs(m_deform.xy) * r.hw + std::abs(m_deform.yy) * r.hh;
    r.serial = static_cast<float>(m_serial);
    r.yields = m_yields ? 1.0f : 0.0f;
    return r;
}

void BlobRect::updatePolish() {
    if (!m_group)
        return;
    m_drawnGeometry = QRectF(x(), y(), width(), height());
    m_group->advance();

    const auto smoothing = static_cast<float>(m_group->smoothing());
    m_reach = reach(smoothing);
    m_reachInFrame = reachIn(frame(), smoothing);
    collectRects(smoothing);
    squareCorners(smoothing);
    findMiddle();
    if (m_moving)
        rest();
}

// This rect and the ones it can flow into
void BlobRect::collectRects(float smoothing) {
    m_count = 0;
    m_self = -1;
    if (width() <= 0 || height() <= 0)
        return;
    m_self = 0; // Itself first, so a full list never leaves it out
    m_rects[m_count++] = dataIn(frame());
    for (const BlobRect* other : m_group->rects()) {
        if (m_count == k_maxRects)
            break;
        if (other == this || other->width() <= 0 || other->height() <= 0)
            continue;
        if (m_reachInFrame.intersects(other->reachIn(frame(), smoothing)))
            m_rects[m_count++] = other->dataIn(frame());
    }
}

// A corner at a neighbour's edge is squared, so the join there has no notch. Full radius both well outside the
// neighbour and deep inside it, where it's buried and squaring it would only crease the inside. Both sides ease, or the
// radius would snap as a corner crosses the edge
void BlobRect::squareCorners(float smoothing) {
    for (int i = 0; i < m_count; ++i) {
        auto& r = m_rects[i];
        const float cornerX[4] = { r.cx + r.hw, r.cx + r.hw, r.cx - r.hw, r.cx - r.hw };
        const float cornerY[4] = { r.cy - r.hh, r.cy + r.hh, r.cy + r.hh, r.cy - r.hh };
        for (int k = 0; k < 4; ++k) {
            float keep = 1.0f;
            for (int j = 0; j < m_count; ++j) {
                if (j == i)
                    continue;
                const float d = distanceToBox(cornerX[k], cornerY[k], m_rects[j]);
                keep = std::min(keep, std::max(smoothstep(0.0f, smoothing, d), smoothstep(0.0f, -smoothing, d)));
            }
            r.radius[k] = std::max(r.radius[k] * keep, k_minRadius);
        }
    }
}

// The part of this rect that's certainly inside it and certainly its own to draw: plain fill, which the shader does
// without working out any distance. Most of a drawer is this
void BlobRect::findMiddle() {
    m_middle = QRectF();
    if (m_self < 0)
        return;
    const auto& me = m_rects[m_self];
    // Clear of the rounded corners (an arc cuts 0.293 r off its corner), and of the edge's antialiasing
    const float inset = 0.3f * std::max({ me.radius[0], me.radius[1], me.radius[2], me.radius[3] }) + 3.0f;
    float hw = me.hw - inset;
    float hh = me.hh - inset;
    if (hw <= 0 || hh <= 0)
        return;
    // Deformed, its corners have to come back inside the undeformed one
    const float backX = std::abs(me.inv00) * hw + std::abs(me.inv01) * hh;
    const float backY = std::abs(me.inv01) * hw + std::abs(me.inv11) * hh;
    const float fit = std::min({ 1.0f, hw / backX, hh / backY });
    hw *= fit;
    hh *= fit;
    float left = -hw, top = -hh, right = hw, bottom = hh; // About the centre
    // Where a rect that goes before it reaches in, that one draws: give up the smallest strip that has it all
    for (int i = 0; i < m_count; ++i) {
        const auto& r = m_rects[i];
        if (i == m_self || !drawsInside(r, me))
            continue;
        const float rl = r.cx - r.boundX - 2 - me.cx, rr = r.cx + r.boundX + 2 - me.cx;
        const float rt = r.cy - r.boundY - 2 - me.cy, rb = r.cy + r.boundY + 2 - me.cy;
        if (rr <= left || rl >= right || rb <= top || rt >= bottom)
            continue;
        const float cuts[4] = { rr - left, right - rl, rb - top, bottom - rt };
        const float across = right - left, down = bottom - top;
        const float lost[4] = { cuts[0] * down, cuts[1] * down, cuts[2] * across, cuts[3] * across };
        switch (std::min_element(lost, lost + 4) - lost) {
        case 0: left = rr; break;
        case 1: right = rl; break;
        case 2: top = rb; break;
        default: bottom = rt;
        }
        if (left >= right || top >= bottom)
            return;
    }
    // Not worth the extra corners when it's small
    if (right - left < 16 || bottom - top < 16)
        return;
    const QPointF centre(width() / 2.0, height() / 2.0);
    m_middle = QRectF(QPointF(left, top) + centre, QPointF(right, bottom) + centre);
}

// ── Drawing ────────────────────────────────────────────────────────────────

QSGNode* BlobRect::updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData* data) {
    Q_UNUSED(data);
    if (!m_group || m_self < 0) {
        delete oldNode;
        return nullptr;
    }

    // Four corners round everything it can draw on, and four round its middle: a frame of four strips for the shader
    // to work out, and the middle with corners of its own, which say so. The two share their edges exactly, so every
    // pixel is in one of them
    static constexpr quint16 k_indices[] = {
        0, 1, 4, 1, 5, 4, 1, 2, 5, 2, 6, 5, 2, 3, 6, 3, 7, 6, 3, 0, 7, 0, 4, 7, // The frame
        8, 9, 11, 9, 10, 11, // The middle
    };
    auto* node = static_cast<QSGGeometryNode*>(oldNode);
    if (!node) {
        node = new QSGGeometryNode;
        auto* geometry = new QSGGeometry(QSGGeometry::defaultAttributes_TexturedPoint2D(), 12, int(std::size(k_indices)),
            QSGGeometry::UnsignedShortType);
        geometry->setDrawingMode(QSGGeometry::DrawTriangles);
        std::copy(std::begin(k_indices), std::end(k_indices), geometry->indexDataAsUShort());
        node->setGeometry(geometry);
        node->setFlag(QSGNode::OwnsGeometry);
        node->setMaterial(new BlobMaterial);
        node->setFlag(QSGNode::OwnsMaterial);
    }

    // Each corner says where it lands in the frame, so the pixels are read the right way round however the rect sits
    // in it. The middle's say k_plain instead (blob.frag)
    constexpr float k_plain = 1e9f;
    auto* v = node->geometry()->vertexDataAsTexturedPoint2D();
    const QRectF middle = m_middle.isEmpty() ? QRectF(m_reach.center(), QSizeF(0, 0)) : m_middle;
    const auto corners = [](const QRectF& r) { return std::array{ r.topLeft(), r.topRight(), r.bottomRight(), r.bottomLeft() }; };
    const auto outer = corners(m_reach);
    const auto inner = corners(middle);
    const QQuickItem* in = frame();
    for (size_t i = 0; i < 4; ++i) {
        const auto set = [&](size_t at, QPointF local) {
            const QPointF f = toFrame(in, local);
            v[at].set(float(local.x()), float(local.y()), float(f.x()), float(f.y()));
        };
        set(i, outer[i]);
        set(i + 4, inner[i]);
        v[i + 8].set(float(inner[i].x()), float(inner[i].y()), k_plain, k_plain);
    }
    node->markDirty(QSGNode::DirtyGeometry);

    auto* material = static_cast<BlobMaterial*>(node->material());
    const QColor color = m_group->color();
    material->uniforms = { static_cast<float>(m_group->smoothing()), m_count, m_self,
        { color.redF(), color.greenF(), color.blueF(), color.alphaF() } };
    std::copy_n(m_rects.begin(), m_count, material->rects.begin());
    node->markDirty(QSGNode::DirtyMaterial);
    return node;
}

} // namespace ninomae::blobs
