pragma Singleton
import QtQuick
import Quickshell
Singleton {
    id: root
    /**
     * Opens a link that came from outside (a notification, a game's news) only if it's a web or email link:
     * file://, steam:// and other schemes could start programs or open files. Returns whether it opened
     */
    function openWebLink(link) {
        if (!/^(https?:|mailto:)/i.test(String(link ?? "").trim())) {
            console.warn("[StringUtils] not opening a link that isn't a web or email link:", link);
            return false;
        }
        Qt.openUrlExternally(String(link).trim());
        return true;
    }
    /**
     * Formats a string according to the args that are passed inc
     * @param { string } str
     * @param  {...any} args
     * @returns { string }
     */
    function format(str, ...args) {
        return str.replace(/{(\d+)}/g, (match, index) => typeof args[index] !== 'undefined' ? args[index] : match);
    }
    /**
     * Returns the domain of the passed in url or null
     * @param { string } url
     * @returns { string| null }
     */
    function getDomain(url) {
        const match = url.match(/^(?:https?:\/\/)?(?:www\.)?([^\/]+)/);
        return match ? match[1] : null;
    }
    /**
     * Cleans up a music title: leading bracketed bits, the tags videos carry ("[uncensored]",
     * "(Official Music Video)", "(Lyrics)") and, given the artist, the artist repeated in it ("Song - Artist")
     * @param { string } title
     * @param { string } artist
     * @returns { string }
     */
    function cleanMusicTitle(title, artist = "") {
        if (!title)
            return "";
        // Brackets
        title = title.replace(/^ *\([^)]*\) */g, " "); // Round brackets
        title = title.replace(/^ *\[[^\]]*\] */g, " "); // Square brackets
        title = title.replace(/^ *\{[^\}]*\} */g, " "); // Curly brackets
        // Japenis brackets
        title = title.replace(/^ *【[^】]*】/, ""); // Touhou
        title = title.replace(/^ *《[^》]*》/, ""); // ??
        title = title.replace(/^ *「[^」]*」/, ""); // OP/ED thingie
        title = title.replace(/^ *『[^』]*』/, ""); // OP/ED thingie
        // Video tags, anywhere: (Official Video), [Official HD Music Video], (Lyrics), [uncensored], (4K)…
        title = title.replace(/\s*[\[(][^\])]*\b(?:official|lyrics?|audio|visuali[sz]er|uncensored|explicit|hd|hq|4k|mv|m\/v|music video|video clip)\b[^\])]*[\])]/gi, "");
        // The artist repeated: "Song - Artist" or "Artist - Song"
        const a = String(artist ?? "").trim();
        if (a !== "") {
            const esc = a.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
            const cut = title.replace(new RegExp(`\\s+[-–—|]\\s+${esc}\\s*$`, "i"), "").replace(new RegExp(`^${esc}\\s+[-–—]\\s+`, "i"), "");
            if (cut.trim() !== "") title = cut;
        }
        return title.trim();
    }
    /**
     * A device's name with its capitals quietened: "CORSAIR VIRTUOSO" → "Corsair Virtuoso". Words of four capitals or
     * more always; in a name that's all capitals, three too ("VIRTUOSO MAX" → "Virtuoso Max"). Words with digits stay
     * @param { string } name
     * @returns { string }
     */
    function quietCaps(name) {
        const text = String(name ?? "");
        const shouting = !/[a-z]/.test(text);
        return text.replace(shouting ? /\b[A-Z]{3,}\b/g : /\b[A-Z]{4,}\b/g, word => word[0] + word.slice(1).toLowerCase());
    }
    /**
     * Converts seconds to a friendly time string (e.g. 1:23 or 1:02:03).
     * @param { number } seconds
     * @returns { string }
     */
    function friendlyTimeForSeconds(seconds) {
        if (isNaN(seconds) || seconds < 0)
            return "0:00";
        seconds = Math.floor(seconds);
        const h = Math.floor(seconds / 3600);
        const m = Math.floor((seconds % 3600) / 60);
        const s = seconds % 60;
        if (h > 0) {
            return `${h}:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`;
        } else {
            return `${m}:${s.toString().padStart(2, '0')}`;
        }
    }
    /**
     * Escapes HTML special characters in a string.
     * @param { string } str
     * @returns { string }
     */
    function escapeHtml(str) {
        if (typeof str !== 'string')
            return str;
        return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
    }
    /**
     * Cleans a cliphist entry by removing leading digits and tab.
     * @param { string } str
     * @returns { string }
     */
    function cleanCliphistEntry(str: string): string {
        return str.replace(/^\d+\t/, "");
    }
    /**
     * Removes the given prefix from the string if present.
     * @param { string } str
     * @param { string } prefix
     * @returns { string }
     */
    function cleanPrefix(str, prefix) {
        if (str.startsWith(prefix)) {
            return str.slice(prefix.length);
        }
        return str;
    }
    /**
     * Removes the first matching prefix from the string if present.
     * @param { string } str
     * @param { string[] } prefixes
     * @returns { string }
     */
    function cleanOnePrefix(str, prefixes) {
        for (let i = 0; i < prefixes.length; ++i) {
            if (str.startsWith(prefixes[i])) {
                return str.slice(prefixes[i].length);
            }
        }
        return str;
    }
    /**
     * Where what's typed is in a name, as the places of its letters: each typed word together somewhere, or running on
     * from the starts of its words ("vscode": Visual Studio Code). Letters only scattered through it don't count: null
     * @param { string } name
     * @param { string } typed
     * @returns { number[] | null }
     */
    function placesIn(name, typed) {
        const text = String(name ?? ""), lower = text.toLowerCase();
        const phrase = String(typed ?? "").trim().toLowerCase();
        const words = lower.includes(phrase) ? [phrase] : phrase.split(/\s+/);
        // After a space or a sign, or a capital after a small letter ("FileZilla"). Not \p{…}: it never matches in QML
        const starts = i => i === 0 || /[\s!-\/:-@\[-`{-~]/.test(text[i - 1])
            || (text[i] !== lower[i] && text[i - 1] !== text[i - 1].toUpperCase());
        const run = (word, at, from) => { // The rest of the word, from its letter `at`, after the place `from`
            if (at === word.length) return [];
            for (let i = from + 1; i < text.length; ++i) {
                if (lower[i] !== word[at] || !((at > 0 && i === from + 1) || starts(i))) continue;
                const rest = run(word, at + 1, i);
                if (rest) return [i, ...rest];
            }
            return null;
        };
        const places = [];
        for (const word of words) {
            let at = lower.indexOf(word);
            for (let i = at; i >= 0; i = lower.indexOf(word, i + 1)) { // At a word's start, if it is at one
                if (starts(i)) { at = i; break; }
            }
            const found = at >= 0 ? Array.from(word, (_, i) => at + i) : text.length <= 120 ? run(word, 0, -1) : null;
            if (!found) return null;
            places.push(...found);
        }
        return places;
    }
    /**
     * How many typos apart two words are: a letter wrong, missing, extra, or two neighbours swapped each count as one.
     * With `startOnly`, how far `a` is from the start of `b` it's nearest to ("setam" from "steam deck")
     * @param { string } a
     * @param { string } b
     * @param { boolean } startOnly
     * @returns { number }
     */
    function typos(a, b, startOnly = false) {
        let before = [], last = Array.from({ length: b.length + 1 }, (_, j) => j);
        for (let i = 1; i <= a.length; ++i) {
            const row = [i];
            for (let j = 1; j <= b.length; ++j) {
                row[j] = Math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
                if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) row[j] = Math.min(row[j], before[j - 2] + 1);
            }
            before = last;
            last = row;
        }
        return startOnly ? Math.min(...last) : last[b.length];
    }
}
