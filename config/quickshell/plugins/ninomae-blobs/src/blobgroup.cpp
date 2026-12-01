#include "blobgroup.hpp"

#include "blobrect.hpp"

namespace ninomae::blobs {

BlobGroup::BlobGroup(QObject* parent)
    : QObject(parent) {}

BlobGroup::~BlobGroup() {
    for (auto* rect : std::as_const(m_rects))
        rect->groupGone();
}

void BlobGroup::setSmoothing(qreal smoothing) {
    if (m_smoothing == smoothing)
        return;
    m_smoothing = smoothing;
    emit smoothingChanged();
    markDirty();
}

void BlobGroup::setColor(const QColor& color) {
    if (m_color == color)
        return;
    m_color = color;
    emit colorChanged();
    markDirty();
}

void BlobGroup::add(BlobRect* rect) {
    if (m_rects.contains(rect))
        return;
    m_rects.append(rect);
    markDirty();
}

void BlobGroup::remove(BlobRect* rect) {
    if (m_rects.removeOne(rect))
        markDirty();
}

void BlobGroup::markDirty() {
    m_advanced = false;
    for (auto* rect : std::as_const(m_rects)) {
        rect->polish();
        rect->update();
    }
}

void BlobGroup::advance() {
    if (m_advanced)
        return;
    m_advanced = true;
    for (auto* rect : std::as_const(m_rects))
        rect->advance();
}

} // namespace ninomae::blobs
