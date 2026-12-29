pragma Singleton
pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import QtQuick
import QtPositioning
import qs.modules.common
/**
 * Current weather and the next hours from Open-Meteo (no API key; wttr.in kept timing out).
 * Location is the city (WeatherLocation.qml, looked up once with Open-Meteo's geocoder) or GPS.
 */
Singleton {
    id: root
    readonly property bool enabled: Config.options.bar.weather.enable
    readonly property int fetchInterval: Config.options.bar.weather.fetchInterval * 60 * 1000
    readonly property string city: WeatherLocation.city
    readonly property string _wanted: `${city}|${WeatherLocation.chosen?.place ?? ""}` // The city, and which one by that name
    readonly property bool useUSCS: Config.options.bar.weather.useUSCS
    // Off until the config has loaded: its built-in default is on, so reading it any sooner started the location
    // service for a moment at every start, even with GPS off in Settings
    property bool gpsActive: false

    // Where to fetch for. Plain properties (not one object mutated in place) so bindings notice changes
    property real lat: 0
    property real lon: 0
    property bool locationValid: false
    property string resolvedCity: ""
    property string resolvedPlace: "" // "Paris, Île-de-France, France": which match the lookup picked
    property string _geocodedCity: "" // The city `lat`/`lon` were looked up for
    property string _lookedUp: "" // The `_wanted` they're for
    property bool cityNotFound: false // The geocoder had no match for the city (a typo, say)

    // `real`, not `int`: Date.now() doesn't fit in 32 bits, which made the cache never hit
    property real _lastFetchTime: 0
    property string _lastKey: ""

    property var data: ({
        uv: 0,
        humidity: "",
        windDir: "N",
        icon: "cloud",
        condition: "",
        city: "",
        wind: "",
        temp: "",
        tempFeelsLike: "",
        isDay: true,
        high: "",
        low: "",
        hourly: [],    // [{ time: Date, icon, condition, temp, pop }] from today's midnight, seven days
        sunEvents: [], // [{ sunrise: bool, time: Date }] the same seven days, in order
        daily: ({})    // By day ("YYYY-MM-DD"), today and the six after: { icon, condition, high, low, pop }
    })
    function forecastOn(key) { return data.daily?.[key] ?? null; }

    onUseUSCSChanged: getData(true)
    on_WantedChanged: Qt.callLater(root.placeChanged) // Once both parts are in
    function placeChanged() {
        root.cityNotFound = false;
        if (root.gpsActive) return;
        root.locationValid = false;
        getData(true);
    }
    onEnabledChanged: if (enabled) getData()
    // Switching between GPS and a city (Settings, the welcome window) takes effect straight away
    Connections {
        target: Config.options.bar.weather
        function onEnableGPSChanged() { if (Config.ready) root.gpsActive = Config.options.bar.weather.enableGPS; }
    }
    Connections {
        target: Config
        function onReadyChanged() { if (Config.ready) root.gpsActive = Config.options.bar.weather.enableGPS; }
    }
    onGpsActiveChanged: {
        if (root.gpsActive && root.enabled) positionSource.start();
        else if (positionSource.active) positionSource.stop(); // Never started: nothing to stop (it warns)
        root.locationValid = false; // The other mode's coordinates
        root.getData(true);
    }

    function getData(force = false) {
        if (!root.enabled) return;
        if (!root.gpsActive) {
            if (!WeatherLocation.loaded) return; // The city file is still loading: its city change fetches
            if (!root.city || root.city.trim().length === 0) {
                console.warn("[WeatherService] No GPS location and no city configured, skipping fetch");
                return;
            }
            if (!root.locationValid || root._lookedUp !== root._wanted) {
                geocode();
                return; // fetch() runs once the coordinates are known
            }
        } else if (!root.locationValid) {
            return; // Waiting for the first GPS fix
        }
        const key = `${root.lat},${root.lon},${root.useUSCS}`;
        if (!force && key === root._lastKey && Date.now() - root._lastFetchTime < root.fetchInterval) return;
        fetch(key);
    }

    function geocode() {
        const picked = WeatherLocation.chosen;
        if (picked) { // Known already
            root.lat = picked.lat;
            root.lon = picked.lon;
            root.resolvedCity = picked.name;
            root.resolvedPlace = picked.place;
            root._geocodedCity = root.city;
            root._lookedUp = root._wanted;
            root.locationValid = true;
            root.getData(true);
            return;
        }
        if (geoProc.running) { geocodeAgain.restart(); return; } // The city changed mid-lookup
        geoProc.lookingUp = root.city;
        geoProc.wanted = root._wanted;
        geoProc.command = ["curl", "-sf", "--max-time", "15",
            `https://geocoding-api.open-meteo.com/v1/search?count=1&name=${encodeURIComponent(root.city.trim())}`];
        geoProc.running = true;
    }
    Process {
        id: geoProc
        property string lookingUp
        property string wanted
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) { // Offline (usually the network isn't up yet at login)
                    retryTimer.restart();
                    return;
                }
                if (geoProc.wanted !== root._wanted) return; // Another since: geocodeAgain
                try {
                    const place = JSON.parse(text).results?.[0];
                    if (!place) {
                        console.warn(`[WeatherService] City not found: ${geoProc.lookingUp}`);
                        if (geoProc.wanted === root._wanted) root.cityNotFound = true;
                        return;
                    }
                    root.lat = place.latitude;
                    root.lon = place.longitude;
                    root.resolvedCity = place.name;
                    root.resolvedPlace = [place.name, place.admin1, place.country].filter(Boolean).join(", ");
                    root.cityNotFound = false;
                    root._geocodedCity = geoProc.lookingUp;
                    root._lookedUp = geoProc.wanted;
                    root.locationValid = true;
                    root.getData(true);
                } catch (e) {
                    console.warn(`[WeatherService] Geocoding failed: ${e.message}`);
                    retryTimer.restart();
                }
            }
        }
    }

    function fetch(key) {
        if (weatherProc.running) { weatherProc.again = weatherProc.key !== key; return; } // Elsewhere: after this one
        const units = root.useUSCS ? "&temperature_unit=fahrenheit&wind_speed_unit=mph" : "";
        weatherProc.key = key;
        weatherProc.command = ["curl", "-sf", "--max-time", "20", "https://api.open-meteo.com/v1/forecast"
            + `?latitude=${root.lat}&longitude=${root.lon}&timezone=auto&forecast_days=7${units}`
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m,"
            + "wind_direction_10m,uv_index"
            + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
            + "&daily=sunrise,sunset,temperature_2m_max,temperature_2m_min,weather_code,precipitation_probability_max"];
        weatherProc.running = true;
    }
    Process {
        id: weatherProc
        property string key
        property bool again: false
        onExited: if (again) { again = false; root.getData(true); }
        stdout: StdioCollector {
            onStreamFinished: {
                if (weatherProc.again) return; // For the place before
                if (text.length === 0) {
                    console.warn("[WeatherService] No response from Open-Meteo");
                    retryTimer.restart();
                    return;
                }
                try {
                    root.refineData(JSON.parse(text));
                    root._lastKey = weatherProc.key;
                    root._lastFetchTime = Date.now();
                } catch (e) {
                    // A reply cut off (the network still coming up after a start or a wake): try again shortly
                    console.warn(`[WeatherService] Unreadable reply from Open-Meteo, retrying: ${e.message}`);
                    retryTimer.restart();
                }
            }
        }
    }

    // WMO weather code → Material Symbol and description (https://open-meteo.com/en/docs)
    function wmoInfo(code, isDay) {
        if (code === 0) return [isDay ? "clear_day" : "clear_night", Translation.tr("Clear")];
        if (code === 1) return [isDay ? "clear_day" : "clear_night", Translation.tr("Mainly clear")];
        if (code === 2) return [isDay ? "partly_cloudy_day" : "partly_cloudy_night", Translation.tr("Partly cloudy")];
        if (code === 3) return ["cloud", Translation.tr("Overcast")];
        if (code === 45 || code === 48) return ["foggy", Translation.tr("Fog")];
        if (code >= 51 && code <= 55) return ["rainy", Translation.tr("Drizzle")];
        if (code === 56 || code === 57) return ["weather_hail", Translation.tr("Freezing drizzle")];
        if (code === 61) return ["rainy", Translation.tr("Light rain")];
        if (code === 63) return ["rainy", Translation.tr("Rain")];
        if (code === 65) return ["rainy", Translation.tr("Heavy rain")];
        if (code === 66 || code === 67) return ["weather_hail", Translation.tr("Freezing rain")];
        if (code === 71) return ["cloudy_snowing", Translation.tr("Light snow")];
        if (code === 73) return ["snowing", Translation.tr("Snow")];
        if (code === 75) return ["snowing_heavy", Translation.tr("Heavy snow")];
        if (code === 77) return ["snowing", Translation.tr("Snow grains")];
        if (code >= 80 && code <= 82) return ["rainy", Translation.tr("Rain showers")];
        if (code === 85 || code === 86) return ["cloudy_snowing", Translation.tr("Snow showers")];
        if (code === 95) return ["thunderstorm", Translation.tr("Thunderstorm")];
        if (code === 96 || code === 99) return ["thunderstorm", Translation.tr("Thunderstorm with hail")];
        return ["cloud", Translation.tr("Unknown")];
    }
    function compassPoint(degrees) {
        const points = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"];
        return points[Math.round(((degrees ?? 0) % 360) / 22.5) % 16];
    }

    property string zoneId: "" // The place's time zone, for Settings to offer (TimeSection)
    function refineData(json) {
        root.zoneId = json.timezone ?? "";
        const c = json.current ?? {};
        const u = json.current_units ?? {};
        const [icon, condition] = wmoInfo(c.weather_code, c.is_day !== 0);
        const round = v => Math.round(v ?? 0);
        const h = json.hourly ?? {};
        const d = json.daily ?? {};
        const hourly = (h.time ?? []).map((t, i) => {
            const [hourIcon, hourCondition] = wmoInfo(h.weather_code?.[i], h.is_day?.[i] !== 0);
            return { time: new Date(t), // Local wall time (timezone=auto)
                     icon: hourIcon, condition: hourCondition, temp: `${round(h.temperature_2m?.[i])}°`, pop: h.precipitation_probability?.[i] ?? 0 };
        });
        const daily = {};
        (d.time ?? []).forEach((t, i) => {
            const [dayIcon, dayCondition] = wmoInfo(d.weather_code?.[i], true);
            daily[t] = { icon: dayIcon, condition: dayCondition, high: `${round(d.temperature_2m_max?.[i])}°`,
                         low: `${round(d.temperature_2m_min?.[i])}°`, pop: d.precipitation_probability_max?.[i] ?? 0 };
        });
        const sunEvents = []; // No flatMap in QML's JS engine
        (d.sunrise ?? []).forEach((rise, i) => {
            sunEvents.push({ sunrise: true, time: new Date(rise) });
            if (d.sunset?.[i]) sunEvents.push({ sunrise: false, time: new Date(d.sunset[i]) });
        });
        root.data = {
            uv: Math.round((c.uv_index ?? 0) * 10) / 10,
            humidity: `${round(c.relative_humidity_2m)}%`,
            windDir: compassPoint(c.wind_direction_10m),
            icon: icon,
            condition: condition,
            city: root.resolvedCity || root.city || Translation.tr("City"),
            wind: `${round(c.wind_speed_10m)} ${u.wind_speed_10m ?? "km/h"}`,
            temp: `${round(c.temperature_2m)}${u.temperature_2m ?? "°C"}`,
            tempFeelsLike: `${round(c.apparent_temperature)}${u.apparent_temperature ?? "°C"}`,
            isDay: c.is_day !== 0,
            high: d.temperature_2m_max ? `${round(d.temperature_2m_max[0])}°` : "",
            low: d.temperature_2m_min ? `${round(d.temperature_2m_min[0])}°` : "",
            hourly: hourly,
            sunEvents: sunEvents,
            daily: daily
        };
    }

    // GPS: coordinates from the position service, the place name from OpenStreetMap
    Process {
        id: reverseGeoProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const addr = JSON.parse(text).address || {};
                    const name = addr.city || addr.town || addr.village || addr.municipality || addr.locality || addr.state || "";
                    if (name.length > 0) root.resolvedCity = name;
                } catch (e) {}
            }
        }
    }
    Component.onCompleted: if (Config.ready) root.gpsActive = Config.options.bar.weather.enableGPS // Loaded already
    PositionSource {
        id: positionSource
        updateInterval: root.fetchInterval
        onPositionChanged: {
            if (position.latitudeValid && position.longitudeValid) {
                // To about 1 km: plenty for the weather and the town's name, without sending (or keeping) the
                // exact spot to Open-Meteo and OpenStreetMap
                const lat = Math.round(position.coordinate.latitude * 100) / 100;
                const lon = Math.round(position.coordinate.longitude * 100) / 100;
                // Moved: the town's name again (not for every update in the same spot, GPS mode's only refresh)
                if (!root.locationValid || lat !== root.lat || lon !== root.lon) {
                    root.lat = lat;
                    root.lon = lon;
                    root.locationValid = true;
                    reverseGeoProc.command = ["curl", "-sf", "--max-time", "15", "-A", "Ninomae-Shell/1.0",
                        `https://nominatim.openstreetmap.org/reverse?lat=${root.lat}&lon=${root.lon}&format=json`];
                    reverseGeoProc.running = true;
                }
                root.getData(); // Throttled by its own fetchInterval
            } else {
                // Keep using the last valid location; give up on GPS if there never was one
                root.gpsActive = root.locationValid;
                console.error("[WeatherService] Failed to get the GPS location.");
            }
        }
        onValidityChanged: {
            if (!positionSource.valid) {
                if (positionSource.active) positionSource.stop();
                root.locationValid = false;
                root.gpsActive = false;
                Quickshell.execDetached(["notify-send", "-a", "Weather", Translation.tr("Weather Service"), Translation.tr("Cannot find a GPS service. Using the fallback method instead."), "-a", "Shell"]);
                console.error("[WeatherService] Could not aquire a valid backend plugin.");
            }
        }
    }
    Timer {
        id: geocodeAgain
        interval: 500
        onTriggered: root.getData(true)
    }
    Timer {
        // A failed lookup tries again soon instead of waiting a whole fetchInterval
        id: retryTimer
        interval: 30000
        onTriggered: root.getData(true)
    }
    Timer {
        // GPS mode refreshes from position updates; the city mode polls. Nothing runs while disabled
        running: root.enabled && !root.gpsActive
        repeat: true
        interval: root.fetchInterval
        triggeredOnStart: true
        onTriggered: root.getData()
    }
}
