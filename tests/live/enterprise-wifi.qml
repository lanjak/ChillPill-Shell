// Live test of 802.1X trust on first use against a real NetworkManager.
// Needs the simulated access point of tests/live/eap-lab.sh, and the D-Bus
// rule dbus/chillpill-wpa-supplicant.conf installed. Run:
//   mkdir -p /tmp/pb/PillBackend
//   ln -sf "$PWD"/build/{qmldir,PillBackend.qmltypes,libPillBackend.so,libPillBackendPlugin.so} /tmp/pb/PillBackend/
//   QT_FORCE_STDERR_LOGGING=1 /usr/lib/qt6/bin/qml -I /tmp/pb -platform offscreen tests/live/enterprise-wifi.qml -- STEP
// Delete the ChillTest-EAP profile (nmcli connection delete) before "trust".
// STEP: trust   probe ChillTest-EAP, print the review, trust it, wait for the connection
//       reject  probe, print the review, cancel
//       saved   connect the saved profile (after "trust"), report the result
//       blocked probe without the D-Bus rule: expects the "stopped before" error
//       stale   probe, then wait until the network leaves the list and comes
//               back (stop hostapd for about 40 s, then start it again), then
//               trust: the access point object of the first scan is gone
// Prints RESULT lines and quits with 0 when the step did what it expects.
import QtQuick
import PillBackend

QtObject {
    id: root
    readonly property string ssid: "ChillTest-EAP"
    readonly property string step: Qt.application.arguments[Qt.application.arguments.length - 1]
    property bool asked: false
    property bool reviewed: false
    property bool wentAway: false

    function listed() {
        const model = WifiController.networks
        for (let i = 0; i < model.rowCount(); ++i)
            if (model.data(model.index(i, 0), 257) === ssid) return true
        return false
    }

    function log(s) { console.log("RESULT " + s) }
    function done(ok) { log(ok ? "PASS" : "FAIL"); Qt.exit(ok ? 0 : 1) }

    function tryConnect() {
        if (asked) return
        const model = WifiController.networks
        for (let i = 0; i < model.rowCount(); ++i) {
            const idx = model.index(i, 0)
            // 257 = WifiNetworkModel::SsidRole (Qt::UserRole + 1)
            if (model.data(idx, 257) !== ssid) continue
            asked = true
            log("network found, step " + step)
            if (step === "saved") WifiController.connectToNetwork(ssid)
            else WifiController.connectToNetwork(ssid, "secret-pass", "alice", { eap: "peap", phase2: "mschapv2", anonymousIdentity: "anonymous" })
            return
        }
        WifiController.refreshNetworks(true)
    }

    property Timer poll: Timer { interval: 1000; repeat: true; running: true; onTriggered: root.tryConnect() }
    // "stale": trust only after the access point left the scan list and came back
    property Timer staleWait: Timer {
        interval: 3000; repeat: true
        onTriggered: {
            WifiController.refreshNetworks(true)
            const seen = root.listed()
            if (!seen && !root.wentAway) { root.wentAway = true; root.log("network left the list") }
            if (seen && root.wentAway) { stop(); root.log("network is back, trust"); WifiController.trustCertificate() }
        }
    }
    property Timer deadline: Timer { interval: root.step === "stale" ? 180000 : 60000; running: true; onTriggered: { root.log("timeout"); root.done(false) } }

    property Connections c: Connections {
        target: WifiController
        function onCertificateReviewChanged() {
            const r = WifiController.certificateReview
            if (r.ssid === undefined) return
            root.log("review " + JSON.stringify(r))
            root.reviewed = true
            if (root.step === "reject") { WifiController.rejectCertificate(); root.done(WifiController.certificateReview.ssid === undefined); return }
            if (root.step === "stale") { root.staleWait.start(); return }
            WifiController.trustCertificate()
        }
        function onErrorMessageChanged() {
            const e = WifiController.errorMessage
            if (!e.length) return
            root.log("error " + e)
            if (root.step === "blocked") root.done(e.indexOf("stopped before it showed its certificate") >= 0)
            else if (root.step !== "saved") root.done(false)
        }
        function onInfoMessageChanged() { if (WifiController.infoMessage.length) root.log("info " + WifiController.infoMessage) }
        function onCurrentSsidChanged() {
            root.log("current " + WifiController.currentSsid)
            if (WifiController.currentSsid !== root.ssid) return
            if (root.step === "blocked" || ((root.step === "trust" || root.step === "stale") && !root.reviewed)) { root.log("connected without a review"); root.done(false) }
            else if (root.step === "trust" || root.step === "saved" || root.step === "stale") root.done(true)
        }
    }
}
