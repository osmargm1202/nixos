// SPDX-License-Identifier: GPL-3.0-only
// Fixed password screen over the user's own wallpaper video, blurred.
import QtQuick
import QtQuick.Effects
import QtMultimedia
import "keyboard"

FocusScope {
    id: lock
    property var auth: null
    readonly property var settings: auth ? auth.settings : ({})
    property date now: new Date()
    focus: true

    Timer { interval: 1000; running: true; repeat: true; onTriggered: lock.now = new Date() }
    Rectangle { anchors.fill: parent; color: "#080e18" }

    // Rendered small: the blur hides the resolution and stays cheap on the GPU.
    Item {
        id: backdrop
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.round(width / 4)), Math.max(1, Math.round(height / 4)))
        Image {
            anchors.fill: parent
            source: lock.settings.image || ""
            sourceSize.width: 1280
            // The poster is small: painting it with the form avoids a dark flash.
            asynchronous: !lock.settings.video
            fillMode: Image.PreserveAspectCrop
        }
        VideoOutput {
            id: output
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectCrop
        }
    }
    MediaPlayer {
        id: player
        videoOutput: output
        loops: MediaPlayer.Infinite
        onErrorOccurred: (error, message) => console.warn("Video de bloqueo: " + message)
    }
    // Opening the decoder blocks painting for a moment: show the poster first.
    Timer {
        interval: 60
        running: !!lock.settings.video
        onTriggered: {
            player.source = lock.settings.video
            player.play()
        }
    }
    MultiEffect {
        anchors.fill: parent
        anchors.margins: -48
        source: backdrop
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1.0
        blurMax: 48
        brightness: -0.18
        saturation: 0.1
    }

    Item {
        anchors.fill: parent
        anchors.bottomMargin: keyboard.reservedHeight
        Column {
            anchors.centerIn: parent
            spacing: 18
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(lock.now, "hh:mm AP")
                color: "#f4f6ff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 84
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lock.now.toLocaleDateString(Qt.locale("es_DO"), "dddd, d 'de' MMMM")
                color: "#dfe5fb"; font.pixelSize: 20
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 340; height: 56; radius: height / 2
                color: "#d024273a"
                border.width: 2
                border.color: lock.auth && lock.auth.submitting ? "#eed49f" : "#8aadf4"
                Text {
                    anchors.centerIn: parent
                    visible: password.text === ""
                    text: "Contraseña"
                    color: "#a9b3d6"; font.italic: true; font.pixelSize: 16
                }
                TextInput {
                    id: password
                    anchors.fill: parent; anchors.leftMargin: 24; anchors.rightMargin: 24
                    verticalAlignment: TextInput.AlignVCenter
                    horizontalAlignment: TextInput.AlignHCenter
                    color: "#ffffff"; font.pixelSize: 20
                    echoMode: TextInput.Password
                    selectByMouse: false; clip: true; focus: true
                    enabled: !(lock.auth && lock.auth.submitting)
                    onEnabledChanged: if (enabled) forceActiveFocus()
                    onAccepted: {
                        if (!lock.auth) return
                        lock.auth.sddm.login("", text, 0)
                        text = ""
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                // Fixed size: a Column would skip an empty text and shift the form.
                width: 440; height: 20
                horizontalAlignment: Text.AlignHCenter
                text: lock.auth ? lock.auth.feedback : ""
                textFormat: Text.PlainText
                color: "#ffd5d5"; font.pixelSize: 15
            }
        }
    }
    AuthKeyboard { id: keyboard; anchors.fill: parent; z: 10 }
    onActiveFocusChanged: if (activeFocus) password.forceActiveFocus()
}
