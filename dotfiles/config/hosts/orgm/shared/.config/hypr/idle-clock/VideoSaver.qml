import QtQuick
import QtMultimedia

// Plays the user's wallpaper videos in turn. The small clock changes place so
// that no pixel shows the same thing for long.
Item {
    id: saver
    property var videos: []
    property bool twelveHour: false
    property int index: 0
    property int failures: 0
    property date now: new Date()
    readonly property bool playing: player.hasVideo && player.position > 0
    signal failed()

    function next() {
        index = (index + 1) % videos.length
        load()
    }
    function load() {
        player.stop()
        player.source = videos[index]
        player.play()
    }
    onVideosChanged: if (videos.length) load()

    Rectangle { anchors.fill: parent; color: "black" }
    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
    }
    Rectangle { id: curtain; anchors.fill: parent; color: "black"; opacity: 0 }
    MediaPlayer {
        id: player
        videoOutput: output
        loops: MediaPlayer.Infinite
        onPositionChanged: if (position > 0) saver.failures = 0
        onErrorOccurred: {
            saver.failures += 1
            if (saver.failures >= saver.videos.length) saver.failed()
            else Qt.callLater(saver.next)
        }
    }
    SequentialAnimation {
        id: change
        NumberAnimation { target: curtain; property: "opacity"; to: 1; duration: 900 }
        ScriptAction { script: saver.next() }
        PauseAnimation { duration: 500 }
        NumberAnimation { target: curtain; property: "opacity"; to: 0; duration: 900 }
    }
    Timer { interval: 90000; repeat: true; running: saver.videos.length > 1; onTriggered: change.start() }

    Timer { interval: 1000; repeat: true; running: true; onTriggered: saver.now = new Date() }
    Text {
        id: clock
        x: saver.width * 0.06; y: saver.height * 0.08
        text: Qt.formatDateTime(saver.now, saver.twelveHour ? "hh:mm AP" : "HH:mm")
        color: "white"; opacity: 0.75
        style: Text.Outline; styleColor: "#60000000"
        font.pixelSize: Math.max(32, saver.height * 0.06)
    }
    SequentialAnimation {
        id: move
        NumberAnimation { target: clock; property: "opacity"; to: 0; duration: 700 }
        ScriptAction {
            script: {
                clock.x = saver.width * 0.05 + Math.random() * Math.max(0, saver.width * 0.9 - clock.width)
                clock.y = saver.height * 0.05 + Math.random() * Math.max(0, saver.height * 0.9 - clock.height)
            }
        }
        NumberAnimation { target: clock; property: "opacity"; to: 0.75; duration: 700 }
    }
    Timer { interval: 30000; repeat: true; running: true; onTriggered: move.start() }
}
