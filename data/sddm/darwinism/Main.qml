import QtQuick
import QtQuick.Effects
import SddmComponents 2.0

Item {
    id: root
    width: 1280
    height: 800

    readonly property string bgPath: config.background ? String(config.background) : ""
    readonly property real bgBlur: config.blur !== undefined ? Number(config.blur) : 0.55
    readonly property string fontFamily: config.fontFamily ? String(config.fontFamily) : "Sans"
    readonly property string clockFormat: config.clockFormat ? String(config.clockFormat) : "ddd h:mm AP"

    property int userIndex: Math.max(0, userModel.lastIndex)
    property int sessionIndex: Math.max(0, sessionModel.lastIndex)
    property string errorText: ""
    property int wrongTries: 0

    function currentUserName() {
        const idx = userModel.index(userIndex, 0)
        return userModel.data(idx, Qt.UserRole + 1) || ""
    }

    function currentUserRealName() {
        const idx = userModel.index(userIndex, 0)
        return userModel.data(idx, Qt.UserRole + 2) || currentUserName()
    }

    function currentUserIcon() {
        const idx = userModel.index(userIndex, 0)
        return userModel.data(idx, Qt.UserRole + 4) || ""
    }

    function currentSessionName() {
        const idx = sessionModel.index(sessionIndex, 0)
        return sessionModel.data(idx, Qt.UserRole + 4) || sessionModel.data(idx, Qt.DisplayRole) || "Session"
    }

    function attemptLogin() {
        if (passwordInput.text === "")
            return
        errorText = ""
        sddm.login(currentUserName(), passwordInput.text, sessionIndex)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            passwordInput.text = ""
            root.errorText = "Wrong password"
            root.wrongTries += 1
        }
    }

    // Backdrop: optional wallpaper with soft Mojave blur, or clean dusk gradient.
    Item {
        id: backdropSource
        anchors.fill: parent
        visible: root.bgBlur <= 0
        layer.enabled: root.bgBlur > 0

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#1c2838" }
                GradientStop { position: 0.55; color: "#3d3345" }
                GradientStop { position: 1.0; color: "#7a5343" }
            }
        }

        Image {
            anchors.fill: parent
            visible: root.bgPath !== ""
            source: root.bgPath !== "" ? (root.bgPath.startsWith("/") ? "file://" + root.bgPath : root.bgPath) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    MultiEffect {
        anchors.fill: parent
        visible: root.bgBlur > 0
        source: backdropSource
        blurEnabled: true
        blur: root.bgBlur
        blurMax: 64
        autoPaddingEnabled: false
    }

    Rectangle {
        anchors.fill: parent
        color: "#00000024"
    }

    // Top-right session pill + clock
    Row {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 10
        anchors.rightMargin: 20
        spacing: 14

        Rectangle {
            visible: sessionModel.count > 1
            height: 22
            width: sessionLabel.implicitWidth + 16
            radius: 11
            color: sessionMouse.containsMouse ? "#ffffff38" : "#ffffff22"
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: sessionLabel
                anchors.centerIn: parent
                text: root.currentSessionName()
                color: "#ffffffe6"
                font.family: root.fontFamily
                font.pixelSize: 12
            }

            MouseArea {
                id: sessionMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.sessionIndex = (root.sessionIndex + 1) % sessionModel.count
            }
        }

        Text {
            id: clockText
            anchors.verticalCenter: parent.verticalCenter
            color: "#ffffffe6"
            font.family: root.fontFamily
            font.pixelSize: 13
            text: Qt.formatDateTime(new Date(), root.clockFormat)

            Timer {
                interval: 15000
                running: true
                repeat: true
                onTriggered: clockText.text = Qt.formatDateTime(new Date(), root.clockFormat)
            }
        }
    }

    // Centered Mojave login box
    Item {
        id: loginBox
        width: 280
        height: 240
        property real shakeOffset: 0
        x: Math.round((parent.width - width) / 2) + shakeOffset
        y: Math.round(parent.height * 0.45 - height / 2)

        SequentialAnimation {
            id: shakeAnim
            running: false
            NumberAnimation { target: loginBox; property: "shakeOffset"; to: -14; duration: 55 }
            NumberAnimation { target: loginBox; property: "shakeOffset"; to: 14; duration: 55 }
            NumberAnimation { target: loginBox; property: "shakeOffset"; to: -10; duration: 55 }
            NumberAnimation { target: loginBox; property: "shakeOffset"; to: 8; duration: 55 }
            NumberAnimation { target: loginBox; property: "shakeOffset"; to: 0; duration: 55 }
        }

        Connections {
            target: root
            function onWrongTriesChanged() {
                shakeAnim.restart()
            }
        }

        // Round avatar
        Item {
            id: avatarFrame
            width: 96
            height: 96
            anchors.horizontalCenter: parent.horizontalCenter
            y: 12

            Rectangle {
                id: avatarFallback
                anchors.fill: parent
                radius: width / 2
                color: "#ffffff2e"
                border.width: 1
                border.color: "#ffffff44"
                visible: avatarImage.status !== Image.Ready

                Text {
                    anchors.centerIn: parent
                    text: root.currentUserRealName().slice(0, 1).toUpperCase()
                    color: "#ffffff"
                    font.family: root.fontFamily
                    font.pixelSize: 36
                    font.bold: true
                }
            }

            Image {
                id: avatarImage
                visible: false
                anchors.fill: parent
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                source: root.currentUserIcon()
            }

            Rectangle {
                id: avatarMask
                visible: false
                layer.enabled: true
                anchors.fill: parent
                radius: width / 2
            }

            MultiEffect {
                anchors.fill: parent
                visible: avatarImage.status === Image.Ready
                source: avatarImage
                maskEnabled: true
                maskSource: avatarMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }

        // User name + shadow
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: userNameText.y + 1
            text: userNameText.text
            color: "#00000080"
            font: userNameText.font
        }
        Text {
            id: userNameText
            anchors.horizontalCenter: parent.horizontalCenter
            y: 124
            text: root.currentUserRealName()
            color: "#ffffff"
            font.family: root.fontFamily
            font.pixelSize: 20
            font.bold: false
        }

        // Switch user button when multiple users exist
        Text {
            visible: userModel.count > 1
            anchors.horizontalCenter: parent.horizontalCenter
            y: 152
            text: "Switch User"
            color: "#ffffffb3"
            font.family: root.fontFamily
            font.pixelSize: 11
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.userIndex = (root.userIndex + 1) % userModel.count
                    passwordInput.text = ""
                    passwordInput.forceActiveFocus()
                }
            }
        }

        // Translucent Mojave password pill
        Rectangle {
            id: passwordField
            anchors.horizontalCenter: parent.horizontalCenter
            y: userModel.count > 1 ? 174 : 166
            width: 196
            height: 26
            radius: 5
            color: "#ffffff38"
            border.width: 1
            border.color: "#ffffff4d"

            Text {
                visible: passwordInput.text === ""
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                text: root.errorText !== "" ? root.errorText : "Enter Password"
                color: root.errorText !== "" ? "#ffd2cc" : "#ffffffa6"
                font.family: root.fontFamily
                font.pixelSize: 13
            }

            TextInput {
                id: passwordInput
                x: 10
                width: parent.width - 20 - (arrowButton.visible ? arrowButton.width + 4 : 0)
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                focus: true
                echoMode: TextInput.Password
                passwordMaskDelay: 0
                color: "#ffffff"
                font.family: root.fontFamily
                font.pixelSize: 13
                onAccepted: root.attemptLogin()
            }

            Rectangle {
                id: arrowButton
                visible: passwordInput.text !== ""
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                radius: 9
                color: "#ffffff44"

                Text {
                    anchors.centerIn: parent
                    text: "→"
                    color: "#ffffff"
                    font.pixelSize: 12
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.attemptLogin()
                }
            }
        }
    }

    // Bottom power controls (Sleep / Restart / Shut Down)
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 34
        spacing: 36

        Repeater {
            model: [
                { label: "Sleep", glyph: "☾", enabled: sddm.canSuspend, action: () => sddm.suspend() },
                { label: "Restart", glyph: "↻", enabled: sddm.canReboot, action: () => sddm.reboot() },
                { label: "Shut Down", glyph: "⏻", enabled: sddm.canPowerOff, action: () => sddm.powerOff() }
            ]
            delegate: Column {
                required property var modelData
                visible: modelData.enabled
                spacing: 6

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: powerMouse.containsMouse ? "#ffffff40" : "#ffffff24"
                    border.width: 1
                    border.color: "#ffffff38"

                    Text {
                        anchors.centerIn: parent
                        text: modelData.glyph
                        color: "#ffffff"
                        font.pixelSize: 15
                    }

                    MouseArea {
                        id: powerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modelData.action()
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.label
                    color: "#ffffffcc"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                }
            }
        }
    }

    Component.onCompleted: passwordInput.forceActiveFocus()
}
