// Draws scenes.qml into memory, with no window and no session, and saves each scene as a PNG:
//   render OUTDIR [--scale S]          every scene, with a clock that only moves a frame at a time
//   render OUTDIR --bench [--scale S]  how long a drawer's slide takes the GPU, in real time
// Run it with QT_QPA_PLATFORM=minimalegl EGL_PLATFORM=surfaceless (compare.sh does).
#include <dlfcn.h>
#include <time.h>

#include <QtGui/QGuiApplication>
#include <QtGui/QImage>
#include <QtQml/QQmlComponent>
#include <QtQml/QQmlEngine>
#include <QtQuick/QQuickGraphicsConfiguration>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickRenderControl>
#include <QtQuick/QQuickRenderTarget>
#include <QtQuick/QQuickWindow>
#include <rhi/qrhi.h>

#include <algorithm>
#include <cstdio>
#include <vector>

static bool s_fakeClock = false;
static long long s_fakeNs = 1'000'000'000'000LL;
extern "C" int clock_gettime(clockid_t id, struct timespec* ts) noexcept {
    static const auto real = reinterpret_cast<int (*)(clockid_t, struct timespec*)>(dlsym(RTLD_NEXT, "clock_gettime"));
    if (!s_fakeClock)
        return real(id, ts);
    ts->tv_sec = s_fakeNs / 1'000'000'000;
    ts->tv_nsec = s_fakeNs % 1'000'000'000;
    return 0;
}

int main(int argc, char** argv) {
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
    QGuiApplication app(argc, argv);
    const QStringList args = app.arguments();
    const QString out = args.value(1);
    const bool bench = args.contains("--bench");
    const qreal scale = args.contains("--scale") ? args.value(args.indexOf("--scale") + 1).toDouble() : 1.0;
    const QSize logical(900, 700), pixels = (QSizeF(logical) * scale).toSize();

    QQuickRenderControl control;
    QQuickWindow window(&control);
    QQuickGraphicsConfiguration config;
    config.setTimestamps(bench);
    window.setGraphicsConfiguration(config);
    if (!control.initialize()) { fprintf(stderr, "No OpenGL here\n"); return 2; }
    QRhi* rhi = control.rhi();
    fprintf(stderr, "Drawing with %s\n", rhi->driverInfo().deviceName.constData());
    std::unique_ptr<QRhiTexture> texture(rhi->newTexture(QRhiTexture::RGBA8, pixels, 1, QRhiTexture::RenderTarget | QRhiTexture::UsedAsTransferSource));
    texture->create();
    std::unique_ptr<QRhiRenderBuffer> depth(rhi->newRenderBuffer(QRhiRenderBuffer::DepthStencil, pixels));
    depth->create();
    QRhiTextureRenderTargetDescription desc{QRhiColorAttachment(texture.get())};
    desc.setDepthStencilBuffer(depth.get());
    std::unique_ptr<QRhiTextureRenderTarget> target(rhi->newTextureRenderTarget(desc));
    std::unique_ptr<QRhiRenderPassDescriptor> pass(target->newCompatibleRenderPassDescriptor());
    target->setRenderPassDescriptor(pass.get());
    target->create();
    auto rt = QQuickRenderTarget::fromRhiRenderTarget(target.get());
    rt.setDevicePixelRatio(scale);
    window.setRenderTarget(rt);

    QQmlEngine engine;
    QQmlComponent component(&engine, QUrl::fromLocalFile(QString::fromUtf8(SCENES)));
    if (component.isError()) { fprintf(stderr, "%s\n", qPrintable(component.errorString())); return 2; }

    double gpu = 0;
    const auto frame = [&](QImage* grab) {
        control.polishItems();
        control.beginFrame();
        control.sync();
        control.render();
        QRhiReadbackResult result;
        if (grab) {
            auto* batch = rhi->nextResourceUpdateBatch();
            batch->readBackTexture(QRhiReadbackDescription(texture.get()), &result);
            control.commandBuffer()->resourceUpdate(batch);
        }
        control.endFrame();
        gpu = control.commandBuffer()->lastCompletedGpuTime();
        if (grab) {
            *grab = QImage(reinterpret_cast<const uchar*>(result.data.constData()), pixels.width(), pixels.height(), QImage::Format_RGBA8888_Premultiplied).copy();
            if (rhi->isYUpInFramebuffer())
                grab->flip(Qt::Vertical);
        }
        QCoreApplication::processEvents();
    };
    const auto make = [&](const QString& name) {
        auto* item = qobject_cast<QQuickItem*>(component.createWithInitialProperties({{"scene", name}, {"bench", bench}}));
        item->setParentItem(window.contentItem());
        window.contentItem()->setSize(logical);
        window.setGeometry(0, 0, logical.width(), logical.height());
        item->setSize(logical);
        return item;
    };

    const QStringList scenes = component.create()->property("scenes").toStringList();
    if (bench) {
        for (const QString& name : {QStringLiteral("empty"), QStringLiteral("sidebar"), QStringLiteral("launcher"), QStringLiteral("joined")}) {
            auto* item = make(name);
            std::vector<double> times;
            for (int i = 0; i < 260; ++i) {
                item->setProperty("step", i % 40);
                frame(nullptr);
                rhi->finish();
                if (i >= 60 && gpu > 0) times.push_back(gpu * 1e6);
            }
            std::sort(times.begin(), times.end());
            printf("%-10s median %.0f us\n", qPrintable(name), times.empty() ? -1 : times[times.size() / 2]);
            delete item;
        }
        return 0;
    }
    s_fakeClock = true;
    for (const QString& name : scenes) {
        auto* item = make(name);
        const int steps = item->property("steps").toInt();
        QImage image;
        for (int i = 0; i <= steps; ++i) { // A slide, pictured every few frames: the jelly is in those
            s_fakeNs += 16'666'667;
            item->setProperty("step", i);
            const bool grab = i % 4 == 0 || i == steps;
            frame(grab ? &image : nullptr);
            if (grab && i > 0) image.save(QStringLiteral("%1/%2-%3.png").arg(out, name).arg(i, 2, 10, QLatin1Char('0')));
        }
        for (int i = 0; i < 120; ++i) { s_fakeNs += 16'666'667; frame(nullptr); } // And come to rest
        frame(&image);
        image.save(QStringLiteral("%1/%2-rest.png").arg(out, name));
        QTextStream(stdout) << name << " deform " << item->property("deformText").toString() << "\n";
        delete item;
    }
    return 0;
}
