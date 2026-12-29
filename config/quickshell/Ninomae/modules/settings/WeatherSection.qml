import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * The weather (Settings → Time, calendar & weather): the forecast itself, today big and the six days after beside it, then
 * whether it shows at all, the place (a city, or where the computer is), units and how often it updates.
 */
ContentSection {
    id: section
    readonly property bool shows: Config.options.bar.weather.enable
    readonly property bool followsMe: Config.options.bar.weather.enableGPS
    readonly property bool ready: Weather.locationValid && Weather.data.temp !== ""
    readonly property string place: followsMe ? Weather.resolvedCity : Weather.resolvedPlace
    readonly property string waiting: followsMe ? Translation.tr("Finding where you are") : WeatherLocation.city === "" ? Translation.tr("Type your city below")
        : Weather.cityNotFound ? Translation.tr("No forecast") : Translation.tr("Getting the forecast")
    readonly property var days: Object.keys(Weather.data.daily).sort().slice(1, 7) // "YYYY-MM-DD", after today there
    // The places by the name that's typed, to pick from: { name, place, region, country, lat, lon }
    property var places: []
    function findPlaces(name) {
        places = [];
        if (name === "") return;
        finder.running = false;
        finder.command = ["curl", "-sf", "--max-time", "15",
            `https://geocoding-api.open-meteo.com/v1/search?count=10&name=${encodeURIComponent(name)}`];
        finder.running = true;
    }
    Process {
        id: finder
        stdout: StdioCollector {
            onStreamFinished: {
                const found = [];
                try {
                    for (const r of JSON.parse(text).results ?? []) {
                        const place = [r.name, r.admin1, r.country].filter(Boolean).join(", ");
                        if (!found.some(f => f.place === place)) found.push({ name: r.name, place, region: r.admin1 || r.name, country: r.country ?? "", lat: r.latitude, lon: r.longitude });
                    }
                } catch (e) {} // Offline: nothing to pick from
                section.places = found.filter(f => f.name === found[0].name).slice(0, 6); // Not London Colney for London
            }
        }
    }
    title: Translation.tr("Weather")
    icon: "partly_cloudy_day"

    RowLayout { // The forecast
        visible: section.shows
        Layout.fillWidth: true
        Layout.margins: 6
        spacing: 4
        Rectangle { // Now
            Layout.fillWidth: true
            Layout.preferredWidth: 2.6 // Shares: a day's is 1
            implicitHeight: 150
            radius: Appearance.rounding.inWell
            color: Appearance.colors.colLayer3Accent
            RowLayout {
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: foot.top; leftMargin: 18; rightMargin: 14; topMargin: 8 }
                spacing: 16
                MaterialSymbol {
                    text: section.ready ? Weather.data.icon : "partly_cloudy_day"
                    fill: 1
                    iconSize: 54
                    color: Appearance.colors.colPrimary
                    opacity: section.ready ? 1 : Appearance.fadeOff
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        visible: section.ready
                        text: Weather.data.temp
                        font.pixelSize: 32
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: !section.ready ? section.waiting
                            : Translation.tr("%1, feels like %2").arg(Weather.data.condition).arg(`${parseInt(Weather.data.tempFeelsLike)}°`)
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer1
                    }
                }
            }
            RowLayout { // Where, and today's high and low
                id: foot
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 14; bottomMargin: 14 }
                visible: section.ready
                spacing: 4
                MaterialSymbol { text: "location_on"; iconSize: 15; color: Appearance.colors.colSubtextGlass }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: section.place
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
                StyledText {
                    text: `${Weather.data.high} / ${Weather.data.low}`
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }
            }
        }
        Repeater { // The days after, empty tiles until they're here
            model: section.ready ? section.days : ["", "", "", "", "", ""]
            Rectangle {
                id: day
                required property string modelData
                readonly property var forecast: Weather.data.daily[modelData] ?? null
                readonly property bool mayRain: (forecast?.pop ?? 0) >= 20
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 150
                radius: Appearance.rounding.inWell
                color: Appearance.ink(0.04)
                ColumnLayout {
                    visible: day.forecast !== null
                    anchors.centerIn: parent
                    spacing: 3
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: {
                            const [y, m, d] = day.modelData.split("-").map(Number);
                            return day.modelData ? Qt.formatDate(new Date(y, m - 1, d, 12), "ddd d") : "";
                        }
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: day.forecast?.icon ?? ""
                        fill: 1
                        iconSize: 30
                        color: Appearance.colors.colPrimary
                    }
                    StyledText { // High, low
                        Layout.alignment: Qt.AlignHCenter
                        textFormat: Text.StyledText
                        text: day.forecast ? `<b>${day.forecast.high}</b>&nbsp; ${day.forecast.low}` : ""
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer1
                    }
                    Row { // The chance of rain or snow, from 20 %. Its line is always there, so the days line up
                        Layout.alignment: Qt.AlignHCenter
                        opacity: day.mayRain ? 1 : 0
                        spacing: 3
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (day.forecast?.icon ?? "").includes("snow") ? "weather_snowy" : "water_drop"
                            fill: 1
                            iconSize: 13
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            text: `${day.forecast?.pop ?? 0}%`
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }
        }
    }
    ConfigSwitch {
        text: Translation.tr("Show the weather")
        description: Translation.tr("Under the clock and in the calendar")
        option: "bar.weather.enable"
    }
    SettingRow { // A city, or where the computer is: typing a city goes back to it
        visible: section.shows
        readonly property bool lost: !section.followsMe && Weather.cityNotFound
        text: Translation.tr("Place")
        description: lost ? Translation.tr("Couldn't find %1, check the spelling").arg(WeatherLocation.city) : Translation.tr("A city, or wherever this computer is")
        descriptionColor: lost ? Appearance.colors.colError : undefined
        RippleButtonWithIcon {
            materialIcon: "my_location"
            mainText: Translation.tr("Where I am")
            colBackground: section.followsMe ? Appearance.colors.colLayer3Accent : Appearance.ink(0.07)
            colBackgroundHover: section.followsMe ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.11)
            onClicked: Config.options.bar.weather.enableGPS = !section.followsMe
            Rectangle { // On: rimmed, as a picked style
                anchors.fill: parent
                visible: section.followsMe
                radius: height / 2
                color: "transparent"
                border { width: 1.5; color: Appearance.colors.colPrimary }
            }
        }
        ChipField {
            readonly property string at: section.followsMe ? "" : WeatherLocation.city
            onAtChanged: text = at
            Component.onCompleted: text = at
            icon: "location_on"
            Layout.preferredWidth: 260
            placeholderText: section.followsMe ? Translation.tr("Or a city") : Translation.tr("City")
            onAccepted: section.findPlaces(text.trim()) // Enter on the same city: to pick another by that name
            onEditingFinished: { // Looked up once it's all typed
                const city = text.trim();
                if (city !== at) section.findPlaces(city);
                if (city !== "" && city !== at) {
                    WeatherLocation.setCity(city);
                    Config.options.bar.weather.enableGPS = false;
                }
                text = at;
            }
        }
    }
    ColumnLayout { // Several by that name: which one, until it's picked. A tile each, its region over its country
        id: which
        visible: section.shows && !section.followsMe && section.places.length > 1
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        spacing: 8
        StyledText {
            Layout.leftMargin: 10
            Layout.topMargin: 12
            text: Translation.tr("Which %1?").arg(section.places[0]?.name ?? "")
            color: Appearance.colors.colOnLayer1
        }
        GridLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 6
            columns: which.width >= 900 ? section.places.length : 3
            columnSpacing: 4
            rowSpacing: 4
            uniformCellWidths: true
            Repeater {
                model: section.places
                RippleButton {
                    id: placeTile
                    required property var modelData
                    readonly property bool current: Weather.locationValid && Weather.resolvedPlace === modelData.place
                    Layout.fillWidth: true
                    implicitHeight: 58
                    padding: 0
                    buttonRadius: Appearance.rounding.inWell
                    colBackground: current ? Appearance.colors.colLayer3Accent : Appearance.ink(0.04)
                    colBackgroundHover: current ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.09)
                    onClicked: {
                        const { name, place, lat, lon } = modelData;
                        section.places = [];
                        WeatherLocation.setCity(name, { name, place, lat, lon });
                    }
                    Rectangle { // The one it's showing: rimmed
                        anchors.fill: parent
                        visible: placeTile.current
                        radius: Appearance.rounding.inWell
                        color: "transparent"
                        border { width: 1.5; color: Appearance.colors.colPrimary }
                    }
                    contentItem: Item {
                        ColumnLayout {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 12 }
                            spacing: 1
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: placeTile.modelData.region
                                font.weight: Font.DemiBold
                                color: placeTile.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: placeTile.modelData.country
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
            }
        }
    }
    ConfigChoiceRow {
        visible: section.shows
        text: Translation.tr("Units")
        option: "bar.weather.useUSCS"
        options: [{ displayName: Translation.tr("<b>°C</b>&nbsp; Celsius"), value: false }, { displayName: Translation.tr("<b>°F</b>&nbsp; Fahrenheit"), value: true }]
    }
    ConfigChoiceRow {
        visible: section.shows
        text: Translation.tr("Update every")
        option: "bar.weather.fetchInterval"
        options: [
            { displayName: Translation.tr("10 min"), value: 10 },
            { displayName: Translation.tr("30 min"), value: 30 },
            { displayName: Translation.tr("1 h"), value: 60 }
        ]
    }
}
