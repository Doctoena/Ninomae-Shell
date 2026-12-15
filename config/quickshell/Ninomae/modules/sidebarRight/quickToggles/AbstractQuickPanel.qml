import QtQuick
Rectangle {
    id: root
    color: "transparent" // The tiles draw themselves, straight on the sidebar
    signal openAudioOutputPage()
    signal openAudioInputPage()
    signal openBluetoothPage()
    signal openNightLightPage()
    signal openWifiPage()
    signal openMore(var from) // The small toggles' ⋯: the sidebar's menu, under `from`
}
