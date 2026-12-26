pragma Singleton
import QtQuick
import Quickshell
import qs.services
import qs.modules.common

/**
 * Between a window rule's effects and the windows already open (Settings → Windows): `use` puts a rule's windows where
 * it says, as Hyprland only does that as one opens. `effectsOf` is the other way, a rule from where a window is.
 */
Singleton {
    id: root
    readonly property string rightEdge: "monitor_w-window_w-20"
    readonly property string bottomEdge: "monitor_h-window_h-20"

    // ── The open windows ──
    function whole(pattern, text) { // As Hyprland matches: all of the text
        try { return new RegExp(`^(?:${pattern})$`).test(text ?? ""); } catch (e) { return false; }
    }
    function matches(rule) {
        const m = rule?.match ?? {};
        if (!m.class && !m.title) return [];
        return (HyprlandData.windowList ?? []).filter(w => (!m.class || root.whole(m.class, w.class)) && (!m.title || root.whole(m.title, w.title))
            && (m.float === undefined || m.float === w.floating) && (m.xwayland === undefined || m.xwayland === w.xwayland));
    }
    // A screen as Hyprland counts it: x, y, width and height after its scale and turn, and a 16:9 middle's width at most
    function screenOf(id) {
        const m = (HyprlandData.monitors ?? []).find(m => m.id === id) ?? (HyprlandData.monitors ?? [])[0];
        if (!m) return null;
        const turned = m.transform % 2 === 1;
        const w = (turned ? m.height : m.width) / m.scale, h = (turned ? m.width : m.height) / m.scale;
        return { x: m.x, y: m.y, w: w, h: h, wide: Math.min(w, h * 16 / 9), top: m.reserved?.[1] ?? 0 };
    }

    // ── A rule, on them ──
    // "60% 65%" (services/WindowRules.qml's screenPart), pixels, or an edge, as pixels
    function pixels(text, screen, size) {
        const parts = String(text ?? "").trim().split(/\s+/);
        if (parts.length !== 2) return null;
        const one = (token, across) => {
            const m = /^(\d+(?:\.\d+)?)(%?)$/.exec(token);
            const whole = across ? screen.wide : screen.h;
            if (m) return !m[2] ? Number(m[1]) : size && across && m[1] > 50 ? screen.w - whole * (1 - m[1] / 100) : whole * m[1] / 100;
            return !size ? NaN : token === root.rightEdge ? screen.w - size[0] - 20 : token === root.bottomEdge ? screen.h - size[1] - 20 : NaN;
        };
        const out = [one(parts[0], true), one(parts[1], false)].map(Math.round);
        return out.some(isNaN) ? null : out;
    }
    function use(rule) {
        const calls = [];
        for (const w of root.matches(rule)) calls.push(...root.callsFor(w, rule.effects ?? {}));
        if (calls.length > 0) Quickshell.execDetached(["hyprctl", "eval", calls.map(c => `hl.dispatch(hl.dsp.window.${c})`).join(" ")]);
        HyprlandData.updateAll();
    }
    function callsFor(w, e) {
        const it = `window = "address:${w.address}"`;
        const calls = [];
        const where = String(e.workspace ?? "").replace(/ silent$/, "");
        let monitor = w.monitor;
        if (where !== "" && where !== String(w.workspace?.name)) {
            calls.push(`move({ workspace = "${where.replace(/["\\]/g, "")}", follow = false, ${it} })`);
            const id = (HyprlandData.workspaces ?? []).find(s => s.name === where)?.monitorID;
            if (id !== undefined) monitor = id;
        }
        if (e.fullscreen || e.maximize) return calls.concat([`fullscreen({ mode = "${e.fullscreen ? "fullscreen" : "maximized"}", action = "set", ${it} })`]);
        const floats = e.float ? true : e.tile ? false : w.floating;
        if ((e.float || e.tile) && w.fullscreen > 0) calls.push(`fullscreen({ mode = "${w.fullscreen === 1 ? "maximized" : "fullscreen"}", action = "unset", ${it} })`);
        if (w.pinned && !(floats && e.pin) && (e.float || e.tile)) calls.push(`pin({ action = "unset", ${it} })`);
        if (floats !== w.floating) calls.push(`float({ action = "${floats ? "set" : "unset"}", ${it} })`);
        const screen = root.screenOf(monitor);
        if (!floats || !screen) return calls;
        const size = root.pixels(e.size, screen, null);
        if (size) calls.push(`resize({ x = ${size[0]}, y = ${size[1]}, ${it} })`);
        const at = e.center ? null : root.pixels(e.move, screen, size ?? w.size);
        if (e.center) calls.push(`center({ ${it} })`);
        else if (at) calls.push(`move({ x = ${Math.round(screen.x + at[0])}, y = ${Math.round(screen.y + at[1])}, ${it} })`);
        if (e.pin && !w.pinned) calls.push(`pin({ action = "set", ${it} })`);
        return calls;
    }

    // ── A window, as a rule ──
    function effectsOf(w) {
        const e = {};
        if (w.workspace?.id > 0) e.workspace = `${w.workspace.name} silent`;
        if (w.fullscreen === 1) e.maximize = true;
        else if (w.fullscreen > 1) e.fullscreen = true;
        else if (!w.floating) e.tile = true;
        const screen = root.screenOf(w.monitor);
        if (!w.floating || w.fullscreen > 0 || !screen) return e;
        e.float = true;
        if (w.pinned) e.pin = true;
        const [width, height] = w.size;
        const x = w.at[0] - screen.x, y = w.at[1] - screen.y;
        e.size = `${Math.min(100, Math.round(width / screen.wide * 100))}% ${Math.min(100, Math.round(height / screen.h * 100))}%`;
        const right = screen.w - x - width, below = screen.h - y - height;
        const near = (gap, most) => gap >= 0 && gap <= most;
        // The middle of the screen, or of what the bar leaves
        if (Math.abs(x - right) < screen.w * 0.03 && Math.abs(y - below) < screen.top + screen.h * 0.04) e.center = true;
        else if ((near(x, 40) || near(right, 40)) && (near(y, 90) || near(below, 40)))
            e.move = `${near(x, 40) ? "20" : root.rightEdge} ${near(y, 90) ? "60" : root.bottomEdge}`;
        else e.move = `${Math.max(0, Math.round(x))} ${Math.max(0, Math.round(y))}`;
        return e;
    }
    // In words, for a list of them: "Floating · 1200 × 800 px · Workspace 2"
    function about(w) {
        const how = w.fullscreen === 1 ? Translation.tr("Maximised") : w.fullscreen > 1 ? Translation.tr("Fullscreen")
            : w.floating ? Translation.tr("Floating") : Translation.tr("Tiled");
        return [how].concat(w.floating && !w.fullscreen ? [`${w.size[0]} × ${w.size[1]} px`] : [])
            .concat(w.workspace?.id > 0 ? [Translation.tr("Workspace %1").arg(w.workspace.name)] : []).join(" · ");
    }
}
