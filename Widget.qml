pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Commons
import qs.Ui as Ui
import "Probe.js" as Probe

Ui.Panel {
    id: root
    moduleName: "archer-nemo.server-monitor"
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    readonly property var connection: setting("connection", null)
    readonly property string destination: connection && Probe.validDestination(connection.destination) ? connection.destination : ""
    readonly property int port: connection && Probe.validPort(connection.port) ? connection.port : 22
    readonly property bool automatic: setting("automatic", true) === true
    readonly property int interval: Math.max(15, Math.min(3600, Number(setting("interval", 60)) || 60))
    readonly property string target: destination ? destination + "|" + port : ""
    property bool paused: false
    property string result: "pending"
    property string sampledTarget: ""
    property var metrics: ({})
    property string serverName: ""
    readonly property string title: serverName || destination.split("@").pop() || strings.t("name")
    property var history: []
    readonly property int historyMinutes: 30
    readonly property int historyWindowMs: historyMinutes * 60000
    readonly property color panelInk: Commons.Color.popups.text
    readonly property color statusColor: result === "reachable" ? "#48c77a" : result === "failed" ? "#f0646b" : "#9299a2"
    readonly property string statusText: strings.t(!target ? "configure" : probe.running ? "checking" : result)
    readonly property color subtleFill: Qt.rgba(panelInk.r, panelInk.g, panelInk.b, 0.055)
    readonly property color dimInk: Qt.rgba(panelInk.r, panelInk.g, panelInk.b, 0.70)
    property bool saveFailed: false
    property bool editing: false
    property bool editingInterval: false
    property bool intervalSaveFailed: false

    Commons.Translations {
        id: strings
        directory: Qt.resolvedUrl("i18n")
    }

    function refresh() {
        if (!target || probe.running || probeCooldown.running)
            return;
        sampledTarget = target;
        probe.command = ["bash", decodeURIComponent(String(Qt.resolvedUrl("probe.sh")).replace(/^file:\/\//, "")), destination, String(port)];
        probeCooldown.restart();
        probe.running = true;
    }

    function openSsh() {
        if (!target)
            return;
        Quickshell.execDetached(["omarchy", "launch", "terminal", "ssh", "-p", String(port), "--", destination]);
    }

    function save(destination, port) {
        saveFailed = false;
        saveProcess.command = ["omarchy", "bar", "set", moduleName, "connection", JSON.stringify({
                destination: destination,
                port: port
            }), "--json"];
        saveProcess.running = true;
    }

    function saveInterval(seconds) {
        intervalSaveFailed = false;
        intervalSaveProcess.command = ["omarchy", "bar", "set", moduleName, "interval", String(seconds), "--json"];
        intervalSaveProcess.running = true;
    }

    function capacity(kib) {
        const units = [strings.t("kib"), strings.t("mib"), strings.t("gib"), strings.t("tib"), strings.t("pib")];
        let value = kib;
        let unit = 0;
        while (value >= 1024 && unit < units.length - 1) {
            value /= 1024;
            unit++;
        }
        return strings.t("capacity").arg(Commons.I18n.formatNumber(value, unit > 0 && value < 100 ? 1 : 0)).arg(units[unit]);
    }

    function metric(name) {
        var value = metrics[name];
        if (value === undefined)
            return "—";
        if (name === "uptime") {
            return strings.t("duration").arg(Commons.I18n.formatNumber(Math.floor(value / 86400))).arg(Commons.I18n.formatNumber(Math.floor(value / 3600) % 24)).arg(Commons.I18n.formatNumber(Math.floor(value / 60) % 60));
        }
        return strings.t("percent").arg(Commons.I18n.formatNumber(value));
    }

    Component.onCompleted: if (target && automatic && !paused)
        initialCheck.restart()

    onTargetChanged: {
        result = "pending";
        metrics = ({});
        history = [];
        serverName = "";
        if (target && automatic && !paused)
            initialCheck.restart();
    }

    Timer {
        id: probeCooldown
        interval: 3000
        onTriggered: if (root.target !== root.sampledTarget && root.automatic && !root.paused)
            root.refresh()
    }

    Timer {
        id: initialCheck
        interval: 300
        onTriggered: if (root.automatic && !root.paused)
            root.refresh()
    }

    Timer {
        interval: root.interval * 1000
        repeat: true
        running: root.target !== "" && root.automatic && !root.paused
        onTriggered: root.refresh()
    }

    Process {
        id: probe
        stdout: StdioCollector {
            id: output
        }
        onExited: function (code) {
            if (root.sampledTarget !== root.target) {
                if (root.automatic && !root.paused)
                    initialCheck.restart();
                return;
            }
            var values = code === 0 ? Probe.parse(output.text) : null;
            root.result = values === null ? "failed" : "reachable";
            root.metrics = values || ({});
            if (values && values.hostname)
                root.serverName = values.hostname;
            root.history = Probe.appendSample(root.history, values, Date.now(), root.historyWindowMs);
        }
    }

    Process {
        id: saveProcess
        onExited: function (code) {
            root.saveFailed = code !== 0;
            if (code === 0)
                root.editing = false;
        }
    }

    Process {
        id: intervalSaveProcess
        onExited: function (code) {
            root.intervalSaveFailed = code !== 0;
            if (code === 0)
                root.editingInterval = false;
        }
    }

    Ui.BarIconButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        iconComponent: Component {
            Item {
                width: 16
                height: 16

                Ui.OpticalGlyph {
                    anchors.fill: parent
                    text: "\uDB81\uDC8B"
                    fontFamily: button.fontFamily
                    fontSize: button.fontSize
                    paintedSize: 16
                    color: root.result === "reachable" && root.metrics.cpu > 90 ? Commons.Color.urgent : root.barForeground
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    width: 6.5
                    height: width
                    radius: width / 2
                    color: root.statusColor
                    border.color: Commons.Color.bar.background
                    border.width: 1

                    Behavior on color {
                        ColorAnimation {
                            duration: Style.duration(160)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
        tooltipText: root.statusText
        onPressed: function (mouseButton) {
            if (mouseButton === Qt.MiddleButton)
                root.refresh();
            else if (mouseButton === Qt.LeftButton)
                root.toggle();
        }
    }

    Ui.KeyboardPanel {
        id: panel
        anchorItem: button
        owner: root
        bar: root.bar
        open: root.opened
        focusTarget: loadedContent
        contentWidth: fittedContentWidth(Style.space(416))
        contentHeight: fittedContentHeight(loadedContentHeight)

        content: Flickable {
            id: viewport
            width: parent.width
            height: parent.height
            implicitHeight: details.implicitHeight
            contentHeight: details.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            focus: true
            function scrollTo(y) {
                contentY = Math.max(0, Math.min(y, contentHeight - height));
            }

            function reveal(item) {
                const top = item.mapToItem(details, 0, 0).y;
                const bottom = top + item.height;
                if (top < contentY)
                    scrollTo(top);
                else if (bottom > contentY + height)
                    scrollTo(bottom - height);
            }

            function focusNext(direction) {
                const controls = (details.setup ? [hostField, portField, saveButton, cancelButton] : root.editingInterval ? [intervalField, intervalSaveButton, intervalCancelButton] : [refreshButton, pauseButton, sshButton, editButton, intervalButton]).filter(control => control.visible && control.enabled);
                if (!controls.length)
                    return;
                const current = controls.findIndex(control => control.activeFocus);
                const next = current < 0 ? (direction > 0 ? 0 : controls.length - 1) : (current + direction + controls.length) % controls.length;
                controls[next].forceActiveFocus(direction > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason);
            }

            onActiveFocusChanged: {
                if (activeFocus && details.setup)
                    hostField.forceActiveFocus();
            }

            Keys.onPressed: function (event) {
                const key = event.key;
                const shift = !!(event.modifiers & Qt.ShiftModifier);
                if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                    return;

                if (key === Qt.Key_Escape) {
                    if (root.editingInterval) {
                        if (!intervalSaveProcess.running)
                            root.editingInterval = false;
                    } else if (root.editing) {
                        root.editing = false;
                        Qt.callLater(function () {
                            editButton.forceActiveFocus();
                        });
                    } else {
                        root.close();
                    }
                } else if (key === Qt.Key_Tab || key === Qt.Key_Backtab) {
                    focusNext(shift || key === Qt.Key_Backtab ? -1 : 1);
                } else if (key === Qt.Key_PageUp || key === Qt.Key_PageDown) {
                    scrollTo(contentY + (key === Qt.Key_PageUp ? -1 : 1) * height * 0.85);
                } else if (!details.setup && !root.editingInterval && (key === Qt.Key_Up || key === Qt.Key_Down)) {
                    scrollTo(contentY + (key === Qt.Key_Up ? -1 : 1) * Style.space(36));
                } else if (!details.setup && !root.editingInterval && (key === Qt.Key_Left || key === Qt.Key_Right)) {
                    focusNext(Commons.Util.readingKey(event) === Qt.Key_Left ? -1 : 1);
                } else if (!details.setup && !root.editingInterval && (key === Qt.Key_Home || key === Qt.Key_End)) {
                    scrollTo(key === Qt.Key_Home ? 0 : contentHeight);
                } else if (!details.setup && !root.editingInterval && key === Qt.Key_F5) {
                    root.refresh();
                } else if (!details.setup && !root.editingInterval && key === Qt.Key_P && pauseButton.visible) {
                    pauseButton.clicked();
                } else if (!details.setup && !root.editingInterval && key === Qt.Key_O && !event.isAutoRepeat) {
                    root.openSsh();
                } else if (!details.setup && !root.editingInterval && key === Qt.Key_E) {
                    details.editConnection();
                } else if (!details.setup && !root.editingInterval && key === Qt.Key_I) {
                    details.editInterval();
                } else {
                    return;
                }
                event.accepted = true;
            }

            ColumnLayout {
                id: details
                width: viewport.width
                spacing: Style.space(12)
                readonly property bool setup: root.editing || !root.target

                function editConnection() {
                    hostField.text = root.destination;
                    portField.text = String(root.port);
                    root.saveFailed = false;
                    root.editing = true;
                    Qt.callLater(function () {
                        hostField.forceActiveFocus();
                        hostField.selectAll();
                    });
                }

                function editInterval() {
                    intervalField.text = String(root.interval);
                    root.intervalSaveFailed = false;
                    root.editingInterval = true;
                    Qt.callLater(function () {
                        intervalField.forceActiveFocus();
                        intervalField.selectAll();
                    });
                }

                Connections {
                    target: root
                    function onEditingIntervalChanged() {
                        if (!root.editingInterval && root.opened)
                            Qt.callLater(function () {
                                intervalButton.forceActiveFocus();
                            });
                    }
                }

                function submitConnection() {
                    if (saveButton.enabled)
                        root.save(hostField.text.trim(), Number(portField.text || "22"));
                }

                onSetupChanged: {
                    if (!setup && root.opened)
                        Qt.callLater(function () {
                            viewport.forceActiveFocus();
                        });
                }

                RowLayout {
                    Layout.fillWidth: true
                    PlainLabel {
                        Layout.fillWidth: true
                        text: root.title
                        elide: Text.ElideMiddle
                        font.pixelSize: Style.font.body * 1.3
                        font.bold: true
                    }
                    RowLayout {
                        visible: !details.setup
                        spacing: Style.space(6)
                        Rectangle {
                            implicitWidth: Style.space(7)
                            implicitHeight: implicitWidth
                            radius: width / 2
                            color: root.statusColor
                        }
                        PlainLabel {
                            text: root.statusText
                        }
                    }
                }

                PlainLabel {
                    Layout.fillWidth: true
                    visible: details.setup
                    text: strings.t("configure")
                    wrapMode: Text.WordWrap
                }

                PlainLabel {
                    visible: details.setup
                    text: strings.t("destination")
                }
                Ui.TextField {
                    id: hostField
                    foreground: root.panelInk
                    visible: details.setup
                    Layout.fillWidth: true
                    placeholderText: "user@host"
                    maximumLength: 253
                    selectByMouse: true
                    activeFocusOnTab: true
                    onAccepted: details.submitConnection()
                    onActiveFocusChanged: if (activeFocus)
                        viewport.reveal(hostField)
                }

                PlainLabel {
                    visible: details.setup
                    text: strings.t("port")
                }
                Ui.TextField {
                    id: portField
                    foreground: root.panelInk
                    visible: details.setup
                    Layout.fillWidth: true
                    text: "22"
                    placeholderText: "22"
                    maximumLength: 5
                    inputMethodHints: Qt.ImhDigitsOnly
                    activeFocusOnTab: true
                    onAccepted: details.submitConnection()
                    onActiveFocusChanged: if (activeFocus)
                        viewport.reveal(portField)
                    validator: IntValidator {
                        bottom: 1
                        top: 65535
                    }
                }

                PlainLabel {
                    Layout.fillWidth: true
                    visible: details.setup && root.saveFailed
                    text: strings.t("saveFailed")
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    visible: details.setup
                    Ui.Button {
                        id: saveButton
                        text: strings.t("save")
                        onActiveFocusChanged: if (activeFocus)
                            viewport.reveal(saveButton)
                        focusable: true
                        enabled: !saveProcess.running && Probe.validDestination(hostField.text.trim()) && Probe.validPort(Number(portField.text || "22"))
                        onClicked: details.submitConnection()
                    }
                    Ui.Button {
                        id: cancelButton
                        visible: root.target !== ""
                        text: strings.t("cancel")
                        onActiveFocusChanged: if (activeFocus)
                            viewport.reveal(cancelButton)
                        focusable: true
                        onClicked: root.editing = false
                    }
                }

                RowLayout {
                    visible: !details.setup
                    Layout.fillWidth: true
                    PlainLabel {
                        Layout.fillWidth: true
                        text: root.destination + (root.port === 22 ? "" : " · " + root.port)
                        color: root.dimInk
                        elide: Text.ElideMiddle
                    }
                    PlainLabel {
                        visible: root.metrics.uptime !== undefined
                        text: strings.t("uptimeValue").arg(root.metric("uptime"))
                        color: root.dimInk
                    }
                }

                PlainLabel {
                    Layout.fillWidth: true
                    visible: !details.setup && root.result === "failed"
                    text: strings.t("details")
                    color: root.dimInk
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    visible: !details.setup
                    Layout.fillWidth: true
                    PlainLabel {
                        Layout.fillWidth: true
                        text: strings.t("performance")
                        font.bold: true
                    }
                    PlainLabel {
                        text: strings.t("history").arg(Commons.I18n.formatNumber(root.historyMinutes))
                        color: root.dimInk
                    }
                }

                RowLayout {
                    visible: !details.setup
                    Layout.fillWidth: true
                    spacing: Style.space(10)

                    Repeater {
                        model: ["cpu", "ram"]
                        delegate: ColumnLayout {
                            id: graphColumn
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            spacing: Style.space(4)

                            RowLayout {
                                Layout.fillWidth: true
                                PlainLabel {
                                    Layout.fillWidth: true
                                    text: strings.t(graphColumn.modelData)
                                }
                                PlainLabel {
                                    text: root.metric(graphColumn.modelData)
                                    font.pixelSize: Style.font.body * 1.2
                                    font.bold: true
                                }
                            }

                            HistoryGraph {
                                Layout.fillWidth: true
                                samples: root.history
                                metric: graphColumn.modelData
                                windowMs: root.historyWindowMs
                                gapMs: root.interval * 1800
                                stroke: graphColumn.modelData === "cpu" ? Commons.Color.accent : root.panelInk
                            }
                        }
                    }
                }

                Rectangle {
                    id: storage
                    readonly property var usage: root.metrics.storage || null
                    readonly property real fraction: usage ? usage.used / usage.total : 0
                    visible: !details.setup
                    Layout.fillWidth: true
                    implicitHeight: storageContent.implicitHeight + Style.space(20)
                    radius: Style.space(8)
                    color: root.subtleFill

                    ColumnLayout {
                        id: storageContent
                        anchors.fill: parent
                        anchors.margins: Style.space(10)
                        spacing: Style.space(7)

                        RowLayout {
                            Layout.fillWidth: true
                            PlainLabel {
                                Layout.fillWidth: true
                                text: strings.t("disk")
                                font.bold: true
                            }
                            PlainLabel {
                                text: storage.usage ? strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(storage.fraction * 100))) : "—"
                                font.pixelSize: Style.font.body * 1.2
                                font.bold: true
                            }
                        }

                        Rectangle {
                            id: capacityTrack
                            Layout.fillWidth: true
                            implicitHeight: Style.space(6)
                            radius: height / 2
                            color: Qt.rgba(root.panelInk.r, root.panelInk.g, root.panelInk.b, 0.15)

                            Rectangle {
                                width: capacityTrack.width * storage.fraction
                                height: parent.height
                                radius: height / 2
                                color: storage.fraction >= 0.9 ? Commons.Color.urgent : Commons.Color.accent
                                Behavior on width {
                                    NumberAnimation {
                                        duration: Style.duration(180)
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }

                        RowLayout {
                            visible: storage.usage !== null
                            Layout.fillWidth: true
                            PlainLabel {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: storage.usage ? strings.t("storageUsed").arg(root.capacity(storage.usage.used)).arg(root.capacity(storage.usage.total)) : ""
                            }
                            PlainLabel {
                                color: root.dimInk
                                text: storage.usage ? strings.t("storageAvailable").arg(root.capacity(storage.usage.available)) : ""
                            }
                        }

                        PlainLabel {
                            visible: storage.usage === null
                            text: strings.t("missing")
                            color: root.dimInk
                        }
                    }
                }

                Rectangle {
                    visible: !details.setup
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Qt.rgba(root.panelInk.r, root.panelInk.g, root.panelInk.b, 0.15)
                }

                GridLayout {
                    visible: !details.setup && !root.editingInterval
                    Layout.fillWidth: true
                    columns: width >= Style.space(360) ? 4 : 2
                    columnSpacing: Style.space(5)

                    Ui.Button {
                        id: refreshButton
                        text: strings.t("refresh")
                        tooltipText: strings.t("refreshKey")
                        onActiveFocusChanged: if (activeFocus)
                            viewport.reveal(refreshButton)
                        focusable: true
                        enabled: !probe.running && !probeCooldown.running
                        onClicked: root.refresh()
                    }
                    Ui.Button {
                        id: pauseButton
                        visible: root.automatic
                        text: strings.t(root.paused ? "resume" : "pause")
                        tooltipText: strings.t("pauseKey")
                        onActiveFocusChanged: if (activeFocus)
                            viewport.reveal(pauseButton)
                        focusable: true
                        onClicked: {
                            root.paused = !root.paused;
                            if (!root.paused)
                                root.refresh();
                        }
                    }
                    Ui.Button {
                        id: sshButton
                        text: strings.t("terminal")
                        tooltipText: strings.t("terminalKey")
                        onActiveFocusChanged: if (activeFocus)
                            viewport.reveal(sshButton)
                        focusable: true
                        onClicked: root.openSsh()
                    }
                    Ui.Button {
                        id: editButton
                        text: strings.t("edit")
                        tooltipText: strings.t("editKey")
                        onActiveFocusChanged: if (activeFocus)
                            viewport.reveal(editButton)
                        focusable: true
                        onClicked: details.editConnection()
                    }
                }

                Ui.Button {
                    id: intervalButton
                    visible: !details.setup && !root.editingInterval
                    focusable: true
                    text: strings.t("intervalButton").arg(Commons.I18n.formatNumber(root.interval))
                    tooltipText: strings.t("intervalKey")
                    onClicked: details.editInterval()
                    onActiveFocusChanged: if (activeFocus)
                        viewport.reveal(intervalButton)
                }

                ColumnLayout {
                    visible: !details.setup && root.editingInterval
                    Layout.fillWidth: true

                    PlainLabel {
                        text: strings.t("intervalLabel")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Ui.TextField {
                            id: intervalField
                            foreground: root.panelInk
                            Layout.fillWidth: true
                            activeFocusOnTab: true
                            maximumLength: 4
                            inputMethodHints: Qt.ImhDigitsOnly
                            validator: IntValidator {
                                bottom: 15
                                top: 3600
                            }
                            onAccepted: if (intervalSaveButton.enabled)
                                root.saveInterval(Number(text))
                            onActiveFocusChanged: if (activeFocus)
                                viewport.reveal(intervalField)
                        }
                        Ui.Button {
                            id: intervalSaveButton
                            text: strings.t("save")
                            focusable: true
                            enabled: intervalField.acceptableInput && !intervalSaveProcess.running
                            onClicked: root.saveInterval(Number(intervalField.text))
                            onActiveFocusChanged: if (activeFocus)
                                viewport.reveal(intervalSaveButton)
                        }
                        Ui.Button {
                            id: intervalCancelButton
                            text: strings.t("cancel")
                            focusable: true
                            enabled: !intervalSaveProcess.running
                            onClicked: root.editingInterval = false
                            onActiveFocusChanged: if (activeFocus)
                                viewport.reveal(intervalCancelButton)
                        }
                    }
                    PlainLabel {
                        visible: root.intervalSaveFailed
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: strings.t("intervalSaveFailed")
                    }
                }

                PlainLabel {
                    visible: !details.setup && (!root.automatic || root.paused)
                    color: root.dimInk
                    text: root.automatic ? strings.t("paused") : strings.t("manual")
                }

                PlainLabel {
                    visible: !details.setup
                    Layout.fillWidth: true
                    color: root.dimInk
                    wrapMode: Text.WordWrap
                    text: strings.t(root.automatic ? "keyboardActions" : "keyboardActionsManual")
                }
            }
        }
    }

    component PlainLabel: Text {
        textFormat: Text.PlainText
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        color: root.panelInk
    }
}
