import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "black"
            FlipClock { anchors.fill: parent; twelveHour: Quickshell.env("ORGM_CLOCK_12H") === "1"; onDismissed: Qt.quit() }
            // Covers the flip clock, which stays below for input and as the fallback.
            Loader {
                id: saver
                property bool failed: false
                readonly property var videos: JSON.parse(Quickshell.env("ORGM_SAVER_VIDEOS") || "[]")
                anchors.fill: parent
                active: videos.length > 0 && !failed
                source: "VideoSaver.qml"
                onLoaded: {
                    item.twelveHour = Quickshell.env("ORGM_CLOCK_12H") === "1"
                    item.videos = videos
                }
                Connections { target: saver.item; function onFailed() { saver.failed = true } }
            }
        }
    }
}
