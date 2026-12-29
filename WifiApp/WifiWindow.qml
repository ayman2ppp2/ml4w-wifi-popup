import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.CustomTheme

PanelWindow {
    id: root

    property bool isOpen: false
    property double dismissedAt: 0
    property string expandedName: ""
    property string error: ""
    property var vpns: []
    property string vpnBusy: ""
    // NetBird runs its own daemon, so it never appears in NetworkManager. Empty when unavailable.
    property string netbird: ""
    readonly property bool netbirdNeedsLogin: ["NeedsLogin", "LoginFailed", "SessionExpired"].includes(netbird)
    property string latency: ""
    // Networks the kernel has heard but NetworkManager hasn't reported yet (it waits for the scan to end).
    property var heard: []
    property string pendingName: ""

    readonly property var device: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var networks: {
        if (!device || !Networking.wifiEnabled) return [];
        // Coarse signal steps keep rows from swapping places while you aim at them.
        const rank = n => (n.connected ? 100 : 0) + (n.known ? 10 : 0) + Math.round(n.signalStrength * 4);
        const ready = device.networks.values.filter(n => n.name !== "");
        const names = new Set(ready.map(n => n.name));
        return ready.concat(heard.filter(n => !names.has(n.name)))
            .sort((a, b) => rank(b) - rank(a) || a.name.localeCompare(b.name));
    }

    // A network is added before its security and saved state are filled in; acting then picks the wrong step.
    function isReady(n) { return !n.early && n.security !== WifiSecurityType.Unknown; }

    // Finish a click made on a row before its network was ready.
    Timer {
        property int tries: 0
        interval: 100
        repeat: true
        running: root.pendingName !== ""
        onRunningChanged: tries = 0
        onTriggered: {
            const name = root.pendingName;
            const n = root.networks.find(n => n.name === name && root.isReady(n));
            if (n) root.activate(n);
            else if (++tries >= 150) { root.pendingName = ""; root.error = `Couldn't reach ${name}. Try again.`; }
        }
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "wifi-popup"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; right: true }
    margins { top: 56; right: 13 }
    implicitWidth: 360
    implicitHeight: content.implicitHeight + 28
    color: "transparent"
    visible: isOpen

    onIsOpenChanged: {
        expandedName = "";
        error = "";
        latency = "";
        pendingName = "";
        heard = [];
        if (isOpen) vpnList.running = true;
    }

    // Known networks show at once; scanning only runs while the popup is open.
    Binding {
        target: root.device
        property: "scannerEnabled"
        value: root.isOpen
        when: root.device !== null
    }

    HyprlandFocusGrab {
        windows: [root]
        active: root.isOpen
        onCleared: {
            root.dismissedAt = Date.now();
            root.isOpen = false;
        }
    }

    Shortcut { sequence: "Escape"; onActivated: root.isOpen = false }

    IpcHandler {
        target: "wifi"
        function toggle(): void {
            // Clicking the bar icon dismisses the popup first; don't reopen it.
            if (!root.isOpen && Date.now() - root.dismissedAt < 300) return;
            root.isOpen = !root.isOpen;
        }
        function open(): void { root.isOpen = true }
        function close(): void { root.isOpen = false }
        function isOpen(): bool { return root.isOpen }
        function status(): string {
            return JSON.stringify({ networks: root.networks.length, early: root.networks.filter(n => n.early).length, vpns: root.vpns.length, latency: root.latency, netbird: root.netbird, error: root.error });
        }
    }

    Process {
        id: vpnList
        command: ["nmcli", "-t", "-f", "UUID,TYPE,ACTIVE,NAME", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: root.vpns = this.text.split("\n")
                .map(l => l.match(/^([^:]+):(wireguard|vpn):(yes|no):(.*)$/))
                .filter(m => m)
                .map(m => ({ uuid: m[1], active: m[3] === "yes", name: m[4].replace(/\\(.)/g, "$1") }))
        }
    }

    Timer {
        interval: 400
        repeat: true
        triggeredOnStart: true
        running: root.isOpen && root.device !== null && Networking.wifiEnabled
        onTriggered: kernelScan.running = true
    }

    Process {
        id: kernelScan
        command: ["iw", "dev", root.device?.name ?? "", "scan", "dump"]
        stdout: StdioCollector { onStreamFinished: if (root.isOpen) root.heard = root.parseHeard(this.text) }
    }

    function parseHeard(dump) {
        const found = new Map();
        for (const bss of dump.split(/^BSS /m).slice(1)) {
            const ssid = bss.match(/^\tSSID: (.+)$/m)?.[1];
            const age = bss.match(/last seen: (\d+) ms ago/)?.[1];
            if (!ssid || !(age < 10000)) continue;
            let name;
            // iw escapes non-ASCII bytes as \xNN.
            try { name = decodeURIComponent(ssid.replace(/%/g, "%25").replace(/\\x([0-9a-f]{2})/g, "%$1")); } catch (e) { continue; }
            if (/^\0*$/.test(name)) continue;
            const strength = Math.max(0, Math.min(1, (Number(bss.match(/signal: (-?[\d.]+)/)?.[1] ?? -100) + 100) / 50));
            if (found.has(name) && found.get(name).signalStrength >= strength) continue;
            // Reuse the earlier entry so its row isn't rebuilt on every poll.
            found.set(name, heard.find(n => n.name === name) ?? {
                early: true, name, signalStrength: strength, known: false, connected: false, stateChanging: false,
                state: ConnectionState.Disconnected,
                security: /^\tcapability:.*Privacy/m.test(bss) ? WifiSecurityType.Unknown : WifiSecurityType.Open
            });
        }
        return [...found.values()];
    }

    // Round trip to the internet (Cloudflare), measured only while the popup is open.
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: root.isOpen && (root.device?.connected ?? false)
        onRunningChanged: if (!running) root.latency = ""
        onTriggered: ping.running = true
    }

    Process {
        id: ping
        command: ["env", "LC_ALL=C", "ping", "-n", "-c", "1", "-W", "3", "1.1.1.1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = this.text.match(/time=([\d.]+)/);
                root.latency = m ? `${Math.max(1, Math.round(m[1]))} ms` : "no reply";
            }
        }
    }

    Process {
        id: vpnToggle
        stderr: StdioCollector { id: vpnError }
        onExited: code => {
            if (code !== 0) root.error = vpnError.text.trim().split("\n")[0] || "The VPN could not be switched";
            root.vpnBusy = "";
            vpnList.running = true;
        }
    }

    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: root.isOpen
        onTriggered: netbirdStatus.running = true
    }

    Process {
        id: netbirdStatus
        command: ["netbird", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.netbird = JSON.parse(this.text).daemonStatus ?? ""; } catch (e) { root.netbird = ""; }
            }
        }
    }

    Process {
        id: netbirdToggle
        property bool cancelled: false
        stderr: StdioCollector { id: netbirdError }
        onExited: code => {
            if (code !== 0 && !cancelled) root.error = "NetBird: " + (netbirdError.text.trim().split("\n")[0].replace(/^Error: /, "") || "could not be switched");
            cancelled = false;
            netbirdStatus.running = true;
        }
    }

    function toggleNetbird() {
        error = "";
        // A login waits on the browser, so a second click gives up on it.
        if (netbirdToggle.running) {
            netbirdToggle.cancelled = true;
            netbirdToggle.running = false;
            return;
        }
        const login = netbirdNeedsLogin;
        netbirdToggle.command = ["netbird", netbird === "Connected" || netbird === "Connecting" ? "down" : "up"];
        netbirdToggle.running = true;
        if (login) isOpen = false; // get out of the way of the login page
    }

    function toggleVpn(vpn) {
        if (vpnToggle.running) return;
        error = "";
        vpnBusy = vpn.uuid;
        vpnToggle.command = ["nmcli", "connection", vpn.active ? "down" : "up", vpn.uuid];
        vpnToggle.running = true;
    }

    function openEditor() {
        Quickshell.execDetached(["nm-connection-editor"]);
        isOpen = false;
    }

    function isOpenNetwork(n) {
        return n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe;
    }

    function takesPassword(n) {
        return [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(n.security);
    }

    function activate(n) {
        error = "";
        pendingName = "";
        if (!isReady(n)) { expandedName = ""; pendingName = n.name; }
        else if (n.connected || n.stateChanging) expandedName = expandedName === n.name ? "" : n.name;
        else if (n.known || isOpenNetwork(n)) n.connect();
        else if (takesPassword(n)) expandedName = expandedName === n.name ? "" : n.name;
        else openEditor();
    }

    component Icon: Text {
        property int code
        text: String.fromCodePoint(code)
        font.family: "FiraCode Nerd Font"
        font.pixelSize: 18
        color: Theme.on_surface
    }

    component Label: Text {
        horizontalAlignment: Text.AlignLeft // keep right-to-left names beside their icon
        font.family: Theme.fontFamily
        font.pixelSize: 14
        color: Theme.on_surface
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }

    component Toggle: Rectangle {
        id: toggle
        property bool on: false
        signal toggled
        implicitWidth: 40
        implicitHeight: 22
        radius: 11
        color: on ? Theme.primary : Theme.surface_container_highest
        opacity: enabled ? 1 : 0.5
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            width: 16; height: 16; radius: 8
            y: 3
            x: toggle.on ? 21 : 3
            color: toggle.on ? Theme.on_primary : Theme.outline
            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: toggle.toggled() }
    }

    component VpnRow: RowLayout {
        id: vpnRow
        property string name
        property string detail: ""
        property bool active: false
        property bool on: active
        property bool ready: true
        signal toggled
        Layout.fillWidth: true
        Layout.leftMargin: 10
        Layout.rightMargin: 6
        spacing: 12
        Icon { code: 0xf0582; color: vpnRow.active ? Theme.primary : Theme.on_surface }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { text: vpnRow.name; Layout.fillWidth: true }
            Label { visible: text !== ""; text: vpnRow.detail; font.pixelSize: 12; color: Theme.on_surface_variant; Layout.fillWidth: true }
        }
        Toggle { on: vpnRow.on; enabled: vpnRow.ready; onToggled: vpnRow.toggled() }
    }

    component Action: Rectangle {
        id: action
        property string text
        property bool primary: false
        signal clicked
        implicitHeight: 32
        implicitWidth: actionLabel.implicitWidth + 24
        radius: 8
        opacity: enabled ? 1 : 0.4
        color: primary ? Theme.primary : (actionMouse.containsMouse ? Theme.surface_container_highest : Theme.surface_container_high)
        Label {
            id: actionLabel
            anchors.centerIn: parent
            text: action.text
            font.pixelSize: 13
            color: action.primary ? Theme.on_primary : Theme.on_surface
        }
        MouseArea {
            id: actionMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: action.clicked()
        }
    }

    // Same gradient edge as the bar.
    Rectangle {
        anchors.fill: parent
        radius: 14
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.primary }
            GradientStop { position: 1; color: Theme.on_primary }
        }
        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 12; color: Theme.surface }
    }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            Label { text: "Wi-Fi"; font.pixelSize: 18; Layout.fillWidth: true }
            Toggle {
                on: Networking.wifiEnabled
                enabled: Networking.wifiHardwareEnabled
                onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
            }
        }

        Label {
            visible: root.error !== ""
            text: root.error
            color: Theme.error
            font.pixelSize: 13
            wrapMode: Text.Wrap
            maximumLineCount: 3
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
        }

        Label {
            visible: root.networks.length === 0
            text: !Networking.wifiHardwareEnabled ? "Wi-Fi is blocked by a hardware switch"
                : !Networking.wifiEnabled ? "Wi-Fi is off"
                : !root.device ? "No Wi-Fi adapter found" : "Looking for networks…"
            color: Theme.on_surface_variant
            Layout.leftMargin: 6
            Layout.topMargin: 6
            Layout.bottomMargin: 6
        }

        ListView {
            id: list
            visible: root.networks.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 380)
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff; width: 6 }
            model: ScriptModel { values: root.networks }

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool expanded: root.expandedName === modelData.name
                readonly property bool asksPassword: expanded && !modelData.connected && !modelData.stateChanging
                width: list.width
                height: rowContent.implicitHeight + 16
                radius: 10
                color: modelData.connected ? Qt.alpha(Theme.primary, 0.16)
                    : rowMouse.containsMouse || expanded ? Theme.surface_container_high : "transparent"

                Connections {
                    target: row.modelData.early ? null : row.modelData
                    function onConnectionFailed(reason) {
                        const badPassword = reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout;
                        root.error = badPassword ? `Wrong password for ${row.modelData.name}` : `Couldn't connect to ${row.modelData.name}`;
                        if (badPassword && root.takesPassword(row.modelData)) root.expandedName = row.modelData.name;
                    }
                    function onConnectedChanged() {
                        if (row.modelData.connected && row.expanded) root.expandedName = "";
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activate(row.modelData)
                }

                ColumnLayout {
                    id: rowContent
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8; leftMargin: 10; rightMargin: 12 }
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 28
                        spacing: 12
                        Icon {
                            code: [0xf092f, 0xf091f, 0xf0922, 0xf0925, 0xf0928][Math.round(row.modelData.signalStrength * 4)]
                            color: row.modelData.connected ? Theme.primary : Theme.on_surface
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label { text: row.modelData.name; Layout.fillWidth: true }
                            Label {
                                visible: text !== ""
                                text: root.pendingName === row.modelData.name ? "Getting ready…"
                                    : row.modelData.state === ConnectionState.Connecting ? "Connecting…"
                                    : row.modelData.state === ConnectionState.Disconnecting ? "Disconnecting…"
                                    : row.modelData.connected ? (root.latency ? `Connected · ${root.latency}` : "Connected")
                                    : row.modelData.known ? "Saved" : ""
                                font.pixelSize: 12
                                color: row.modelData.connected ? Theme.primary : Theme.on_surface_variant
                            }
                        }
                        Icon {
                            visible: !root.isOpenNetwork(row.modelData)
                            code: 0xf033e
                            font.pixelSize: 14
                            color: Theme.outline
                        }
                    }

                    RowLayout {
                        visible: row.expanded && !row.asksPassword
                        Layout.fillWidth: true
                        spacing: 8
                        Action { Layout.fillWidth: true; text: "Disconnect"; onClicked: { row.modelData.disconnect(); root.expandedName = "" } }
                        Action { Layout.fillWidth: true; text: "Forget"; onClicked: { row.modelData.forget(); root.expandedName = "" } }
                    }

                    RowLayout {
                        visible: row.asksPassword
                        Layout.fillWidth: true
                        spacing: 8
                        TextField {
                            id: password
                            property bool shown: false
                            Layout.fillWidth: true
                            implicitHeight: 32
                            leftPadding: 10
                            rightPadding: 34
                            placeholderText: "Password"
                            placeholderTextColor: Theme.outline
                            echoMode: shown ? TextInput.Normal : TextInput.Password
                            color: Theme.on_surface
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            onVisibleChanged: if (visible) forceActiveFocus(); else { text = ""; shown = false }
                            onAccepted: if (join.enabled) join.clicked()
                            background: Rectangle {
                                radius: 8
                                color: Theme.surface_container_lowest
                                border.width: 1
                                border.color: password.activeFocus ? Theme.primary : Theme.outline_variant
                            }
                            Icon {
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                code: password.shown ? 0xf0209 : 0xf0208
                                font.pixelSize: 15
                                color: Theme.on_surface_variant
                                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: password.shown = !password.shown }
                            }
                        }
                        Action {
                            id: join
                            text: "Join"
                            primary: true
                            enabled: password.text.length >= 8
                            onClicked: { root.error = ""; row.modelData.connectWithPsk(password.text) }
                        }
                    }
                }
            }
        }

        Rectangle { visible: root.vpns.length > 0 || root.netbird !== ""; Layout.fillWidth: true; implicitHeight: 1; color: Theme.outline_variant }

        Repeater {
            model: root.vpns
            VpnRow {
                required property var modelData
                name: modelData.name
                active: modelData.active
                on: active !== (root.vpnBusy === modelData.uuid)
                ready: root.vpnBusy === ""
                onToggled: root.toggleVpn(modelData)
            }
        }

        VpnRow {
            visible: root.netbird !== ""
            name: "NetBird"
            detail: netbirdToggle.running && root.netbirdNeedsLogin ? "Waiting for login…"
                : root.netbirdNeedsLogin ? "Login needed"
                : root.netbird === "Connecting" ? "Connecting…" : ""
            active: root.netbird === "Connected"
            on: active !== netbirdToggle.running
            onToggled: root.toggleNetbird()
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.outline_variant }

        Action { Layout.fillWidth: true; text: "Network settings"; onClicked: root.openEditor() }
    }
}
