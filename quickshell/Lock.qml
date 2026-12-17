// Session lock: the same screen as the login greeter (../../archminimal-greeter/greeter),
// drawn on every monitor through ext-session-lock and unlocked with PAM.
//
//   qs -c archminimal ipc call lock lock      (through bin/archminimal-lock, ADR-0013)
//   qs -c archminimal ipc call lock isSecure  true once every screen is covered
//
// If quickshell dies while locked the session stays locked (Hyprland shows its
// fallback screen); archminimal-supervise starts it again, and logind's LockedHint,
// set here once the lock is secure, makes the new one lock at once.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

Scope {
    id: session

    readonly property string user: Quickshell.env("USER")

    // Shared by every monitor, so typing on one shows on all.
    property string password: ""
    property bool busy: false
    property bool failed: false
    property string failMsg: ""
    property string pending: ""
    property int failCount: 0          // bumped on every failure, drives the shake

    function lockNow() {
        // locking again (before sleep, idle lock) drops a draft someone left typed in
        password = ""
        pending = ""
        LauncherState.close()            // no clipboard list or search left open under the lock
        if (sessionLock.locked)
            return
        failed = false
        busy = false
        sessionLock.locked = true
    }

    // logind's LockedHint mirrors the lock, for a shell started again while locked (ADR-0013)
    function setHint(on) {
        Quickshell.execDetached(["busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                                 "org.freedesktop.login1.Session", "SetLockedHint", "b", on ? "true" : "false"])
    }

    Process {
        command: ["loginctl", "show-session", "auto", "-p", "LockedHint", "--value"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() === "yes") session.lockNow()
        }
    }

    function submit() {
        if (busy || password === "")
            return
        pending = password
        busy = true
        failed = false
        if (!pam.start())
            fail("pam unavailable")
    }

    // a typed but unsent password must not wait for the next person at the keyboard
    Timer {
        id: draftTimer
        interval: 60000
        onTriggered: if (!session.busy) session.password = ""
    }
    onPasswordChanged: if (password !== "") draftTimer.restart()

    function fail(message) {
        busy = false
        pending = ""
        password = ""
        failMsg = message
        failed = true
        failCount++
    }

    WlSessionLock {
        id: sessionLock
        locked: false
        onSecureStateChanged: if (secure) session.setHint(true)

        WlSessionLockSurface {
            color: "#28292d"
            LockScreen { anchors.fill: parent; lock: session }
        }
    }

    PamContext {
        id: pam
        user: session.user
        // same stack hyprlock used (auth include login)
        config: "hyprlock"

        onResponseRequiredChanged: {
            if (!responseRequired)
                return
            // the password only answers a hidden prompt; a visible one (user name, code) never gets it
            if (responseVisible) {
                session.fail("unsupported prompt: " + message)
                abort()
                return
            }
            respond(session.pending)
            session.pending = ""
        }

        onCompleted: result => {
            session.pending = ""           // also when PAM succeeded without asking
            if (result === PamResult.Success) {
                session.busy = false
                session.password = ""
                session.failed = false
                sessionLock.locked = false
                session.setHint(false)
            } else if (!session.failed) {     // already failed with a reason (unsupported prompt): keep it
                session.fail("")
            }
        }

        onError: error => session.fail("pam: " + PamError.toString(error))
    }

    IpcHandler {
        target: "lock"
        function lock(): void { session.lockNow() }
        function isLocked(): bool { return sessionLock.locked }
        function isSecure(): bool { return sessionLock.secure }
    }
}
