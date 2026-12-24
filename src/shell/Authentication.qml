// The session's polkit authentication agent: shows the compact macOS-style
// Touch ID / password dialog when the system asks to authorize an action.
// When pam_fprintd is enabled and a finger is enrolled, the prompt waits for
// a fingerprint touch while still offering "Use Password…". The password goes
// straight back to polkit; nothing here keeps it.

import QtQuick
import Quickshell.Io
import Quickshell.Services.Polkit

Item {
    id: authentication

    required property var settings
    required property var dialog

    readonly property var words: settings.config.authentication ?? ({})

    PolkitAgent {
        id: agent
    }
    readonly property var flow: agent.isActive ? agent.flow : null
    property bool asking: false
    property bool hasEnrolledFinger: false
    property bool pamFprintdEnabled: false
    property bool probeDone: false
    property bool openAfterProbe: false

    readonly property bool fingerprintReady: hasEnrolledFinger && pamFprintdEnabled

    // Re-check enrolled fingers & PAM status each time a new auth flow begins
    Process {
        id: probeProcess
        command: [
            "sh", "-c",
            "fp=0; pam=0; "
            + "if command -v fprintd-list >/dev/null 2>&1 && fprintd-list \"${USER:-$(id -un)}\" 2>/dev/null | grep -q '^ - '; then fp=1; fi; "
            + "if grep -qsE '^[[:space:]]*auth[[:space:]]+.*pam_fprintd\\.so' /etc/pam.d/polkit-1 /etc/pam.d/system-auth; then pam=1; fi; "
            + "echo \"$fp:$pam\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(":")
                if (parts.length === 2) {
                    authentication.hasEnrolledFinger = (parts[0] === "1")
                    authentication.pamFprintdEnabled = (parts[1] === "1")
                }
            }
        }
        onExited: {
            authentication.probeDone = true
            if (authentication.openAfterProbe) {
                authentication.openAfterProbe = false
                if (authentication.flow !== null) {
                    authentication.openDialog()
                }
            }
        }
    }

    onFlowChanged: {
        if (flow === null) {
            openAfterProbe = false
            if (asking) {
                asking = false
                dialog.dismiss()
            }
            return
        }
        probeDone = false
        openAfterProbe = true
        probeProcess.running = false
        probeProcess.running = true
    }

    readonly property bool wantsAnswer: flow !== null && flow.isResponseRequired
    onWantsAnswerChanged: {
        if (flow === null) {
            return
        }
        if (asking) {
            dialog.updateRequest({
                waitingForResponse: !flow.isResponseRequired,
                secret: !flow.responseVisible,
                placeholder: words.password_placeholder ?? "Password"
            })
        } else if (wantsAnswer && probeDone) {
            openDialog()
        }
    }

    Connections {
        target: authentication.flow
        ignoreUnknownSignals: true
        function onSupplementaryMessageChanged() {
            if (authentication.asking && authentication.flow !== null) {
                authentication.dialog.updateRequest({
                    text: authentication.displaySubtitle(authentication.flow),
                    isError: authentication.flow.supplementaryIsError
                })
            }
        }
        function onSupplementaryIsErrorChanged() {
            if (authentication.asking && authentication.flow !== null) {
                authentication.dialog.updateRequest({
                    text: authentication.displaySubtitle(authentication.flow),
                    isError: authentication.flow.supplementaryIsError
                })
            }
        }
        function onAuthenticationFailed() {
            if (authentication.asking) {
                authentication.dialog.updateRequest({
                    isError: true,
                    text: authentication.flow?.supplementaryMessage || "Incorrect password. Please try again."
                })
            }
        }
    }

    function displayTitle(request) {
        if (request === null) {
            return ""
        }
        const action = request.actionId ?? ""
        if (action.includes("pkexec")) {
            return "sudo"
        }
        const msg = (request.message ?? "").trim()
        if (msg.length > 0 && msg.length <= 28) {
            return msg
        }
        return "Authentication Required"
    }

    function displaySubtitle(request) {
        if (request === null) {
            return ""
        }
        const supp = (request.supplementaryMessage ?? "").trim()
        if (supp !== "") {
            return supp
        }
        const action = request.actionId ?? ""
        if (action.includes("pkexec")) {
            return "Enter your credentials to execute a command as administrator."
        }
        return (request.message ?? "").trim()
    }

    function openDialog() {
        const request = flow
        if (request === null) {
            return
        }
        asking = true
        const fpMode = fingerprintReady && !request.supplementaryIsError
        dialog.open({
            title: displayTitle(request),
            text: displaySubtitle(request),
            badgeIcon: request.iconName || (words.icon ?? "dialog-password"),
            button: words.button ?? "OK",
            usePasswordButton: words.use_password_button ?? "Use Password…",
            cancel: words.cancel ?? "Cancel",
            placeholder: words.password_placeholder ?? "Password",
            secret: !request.responseVisible,
            isError: request.supplementaryIsError,
            infoText: fpMode ? "" : (words.password_prompt ?? "Enter your password to allow this."),
            fingerprintAvailable: fpMode,
            waitingForResponse: !request.isResponseRequired,
            agreed: typed => {
                if (authentication.flow !== null) {
                    authentication.flow.submit(typed)
                }
            },
            cancelled: () => {
                authentication.asking = false
                if (authentication.flow !== null) {
                    authentication.flow.cancelAuthenticationRequest()
                }
            }
        })
    }
}
