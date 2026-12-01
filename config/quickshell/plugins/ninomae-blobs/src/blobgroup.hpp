#pragma once

#include <qcolor.h>
#include <qlist.h>
#include <qobject.h>
#include <qqmlengine.h>

namespace ninomae::blobs {

class BlobRect;

// The rects that flow into each other, one colour for all of them. They can sit in different parents (a drawer joined
// to another's group), but in one window
class BlobGroup : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal smoothing READ smoothing WRITE setSmoothing NOTIFY smoothingChanged) // The joins' radius
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged)

public:
    explicit BlobGroup(QObject* parent = nullptr);
    ~BlobGroup() override;

    [[nodiscard]] qreal smoothing() const { return m_smoothing; }
    void setSmoothing(qreal smoothing);

    [[nodiscard]] QColor color() const { return m_color; }
    void setColor(const QColor& color);

    void add(BlobRect* rect);
    void remove(BlobRect* rect);
    [[nodiscard]] const QList<BlobRect*>& rects() const { return m_rects; }

    // Something changed: every rect is worked out and drawn again (each one's picture depends on the others)
    void markDirty();
    // Moves every rect's jelly on, once a frame however many of them ask
    void advance();

signals:
    void smoothingChanged();
    void colorChanged();

private:
    qreal m_smoothing = 32.0;
    QColor m_color{ 0x44, 0x88, 0xff };
    QList<BlobRect*> m_rects;
    bool m_advanced = false;
};

} // namespace ninomae::blobs
