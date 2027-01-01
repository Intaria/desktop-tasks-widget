/*
    Tasks — icons-only task manager with transparent task backgrounds.
    Fork of flesheatingbug/harbourtasks (GPL-2.0-or-later).
    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts
import QtQml.Models

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.ksvg as KSvg
import Intaria.Design
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    readonly property var cfg: Plasmoid.configuration
    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical

    // Panel thickness and size of one task cell along the panel.
    readonly property real thickness: vertical ? width : height
    readonly property real cellLength: Math.max(16, Math.round(thickness * cfg.itemLength / 100))
    readonly property real iconPx: Math.max(12, Math.round(thickness * cfg.iconSize / 100))
    readonly property int taskCount: tasksModel.count
    readonly property real contentLength: taskCount > 0
        ? taskCount * cellLength + (taskCount - 1) * cfg.spacing
        : cellLength

    readonly property color accent: cfg.indicatorUseAccent ? Kirigami.Theme.highlightColor : cfg.indicatorColor
    readonly property color attentionColor: Kirigami.Theme.neutralTextColor

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // кнопки заполняют всю высоту панели — контейнер не добавляет поля
    Plasmoid.constraintHints: Plasmoid.CanFillArea
    Plasmoid.status: tasksModel.anyTaskDemandsAttention && cfg.unhideOnAttention
        ? PlasmaCore.Types.NeedsAttentionStatus : PlasmaCore.Types.ActiveStatus

    // ------------------------------------------------------------------ model

    TaskManager.VirtualDesktopInfo { id: virtualDesktopInfo }
    TaskManager.ActivityInfo { id: activityInfo }

    TaskManager.TasksModel {
        id: tasksModel

        virtualDesktop: virtualDesktopInfo.currentDesktop
        screenGeometry: Plasmoid.containment.screenGeometry
        activity: activityInfo.currentActivity

        filterByVirtualDesktop: root.cfg.onlyCurrentDesktop
        filterByScreen: root.cfg.onlyCurrentScreen
        filterByActivity: root.cfg.onlyCurrentActivity
        filterNotMinimized: root.cfg.onlyMinimized

        sortMode: {
            switch (root.cfg.sortMode) {
            case 1: return TaskManager.TasksModel.SortAlpha;
            case 2: return TaskManager.TasksModel.SortVirtualDesktop;
            case 3: return TaskManager.TasksModel.SortActivity;
            default: return TaskManager.TasksModel.SortManual;
            }
        }
        groupMode: root.cfg.groupMode === 0 ? TaskManager.TasksModel.GroupDisabled
                                            : TaskManager.TasksModel.GroupApplications
        groupInline: false
        groupingWindowTasksThreshold: -1

        hideActivatedLaunchers: true
        separateLaunchers: root.cfg.separateLaunchers
        launchInPlace: !root.cfg.separateLaunchers && root.cfg.sortMode === 0

        onLauncherListChanged: {
            if (root.cfg.launchers.join("\n") !== launcherList.join("\n")) {
                root.cfg.launchers = launcherList;
            }
        }

        Component.onCompleted: {
            launcherList = root.cfg.launchers;
        }
    }

    Connections {
        target: Plasmoid.configuration
        function onLaunchersChanged() {
            if (tasksModel.launcherList.join("\n") !== root.cfg.launchers.join("\n")) {
                tasksModel.launcherList = root.cfg.launchers;
            }
        }
    }

    // ---------------------------------------------------------------- helpers

    function dataAt(row, childRow, role) {
        return tasksModel.data(tasksModel.makeModelIndex(row, childRow === undefined ? -1 : childRow), role);
    }

    // Activate the next/previous window across the whole bar (scroll wheel).
    function cycleTasks(step) {
        const n = tasksModel.count;
        if (n === 0) return;
        let current = -1;
        for (let i = 0; i < n; ++i) {
            if (dataAt(i, -1, TaskManager.AbstractTasksModel.IsActive)) { current = i; break; }
        }
        const start = current < 0 ? (step > 0 ? -1 : 0) : current;
        for (let k = 1; k <= n; ++k) {
            const i = (((start + step * k) % n) + n) % n;
            if (!dataAt(i, -1, TaskManager.AbstractTasksModel.IsLauncher)
                && !dataAt(i, -1, TaskManager.AbstractTasksModel.IsStartup)) {
                if (dataAt(i, -1, TaskManager.AbstractTasksModel.IsGroupParent)) {
                    tasksModel.requestActivate(tasksModel.makeModelIndex(
                        i, lastActiveChild(i, dataAt(i, -1, TaskManager.AbstractTasksModel.ChildCount) || 0)));
                } else {
                    tasksModel.requestActivate(tasksModel.makeModelIndex(i));
                }
                return;
            }
        }
    }

    // The group's most recently used window: highest in the stacking order.
    function lastActiveChild(row, count) {
        let best = 0;
        let bestOrder = -1;
        for (let c = 0; c < count; ++c) {
            const order = dataAt(row, c, TaskManager.AbstractTasksModel.StackingOrder);
            if (order > bestOrder) { best = c; bestOrder = order; }
        }
        return best;
    }

    // Activate the next window inside a group; with none of them active, the
    // last used one instead of the first in model order.
    function cycleGroup(row) {
        const count = dataAt(row, -1, TaskManager.AbstractTasksModel.ChildCount) || 0;
        if (count === 0) return;
        let current = -1;
        for (let c = 0; c < count; ++c) {
            if (dataAt(row, c, TaskManager.AbstractTasksModel.IsActive)) { current = c; break; }
        }
        const next = current < 0 ? lastActiveChild(row, count) : (current + 1) % count;
        tasksModel.requestActivate(tasksModel.makeModelIndex(row, next));
    }

    function publishGeometry(item, row) {
        if (row < 0 || !item || !item.visible) return;
        const idx = tasksModel.makeModelIndex(row);
        const p = item.mapToGlobal(0, 0);
        try {
            // Plasma 6.0 – 6.6
            tasksModel.requestPublishDelegateGeometry(idx, Qt.rect(p.x, p.y, item.width, item.height), item);
        } catch (e) {
            try {
                // Plasma 6.7+
                tasksModel.requestPublishDelegateGeometry(idx, item);
            } catch (e2) {}
        }
    }

    // Префиксы рамки кнопки — как в TaskTools.js штатного таскменеджера:
    // направленное семейство (north- для верхней панели) с fallback на базовое
    function taskPrefix(prefix) {
        let effective;
        switch (Plasmoid.location) {
        case PlasmaCore.Types.LeftEdge: effective = "west-" + prefix; break;
        case PlasmaCore.Types.TopEdge: effective = "north-" + prefix; break;
        case PlasmaCore.Types.RightEdge: effective = "east-" + prefix; break;
        default: effective = "south-" + prefix;
        }
        return [effective, prefix];
    }

    function taskPrefixHovered(prefix) {
        return [
            ...taskPrefix((prefix || "launcher") + "-hover"),
            ...prefix ? taskPrefix("hover") : [],
            ...taskPrefix(prefix),
        ];
    }

    function isPinned(url) {
        return url && url.toString() !== "" && tasksModel.launcherPosition(url) !== -1;
    }

    // -------------------------------------------------------- context menu
    property bool menuOpen: false

    // Меню — порт штатного ContextMenu.qml таскменеджера: создаётся на лету
    // для задачи и уничтожается при закрытии
    Component {
        id: contextMenuComponent

        ContextMenu {
            menuTasksModel: tasksModel
            menuTasksRoot: root
            menuVirtualDesktopInfo: virtualDesktopInfo
            menuActivityInfo: activityInfo
        }
    }

    function openContextMenu(task) {
        groupDialog.visible = false;
        menuOpen = true;
        const menu = contextMenuComponent.createObject(task, {
            "visualParent": task,
            "modelIndex": tasksModel.makeModelIndex(task.index),
        });
        menu.show();
    }

    // ---------------------------------------------------------- group popup

    property Item groupTask: null
    property int groupRow: -1

    function toggleGroupDialog(task) {
        if (groupDialog.visible && groupTask === task) {
            groupDialog.visible = false;
            return;
        }
        groupTask = task;
        groupRow = task.index;
        groupDialog.visualParent = task;
        groupDialog.visible = true;
    }

    PlasmaCore.Dialog {
        id: groupDialog
        type: PlasmaCore.Dialog.PopupMenu
        location: Plasmoid.location
        hideOnWindowDeactivate: true
        flags: Qt.WindowStaysOnTopHint
        visible: false

        mainItem: Item {
            width: Kirigami.Units.gridUnit * 16
            height: groupColumn.implicitHeight
            Layout.minimumWidth: width
            Layout.minimumHeight: height
            Layout.maximumHeight: height

            DelegateModel {
                id: groupChildren
                model: tasksModel
                rootIndex: tasksModel.makeModelIndex(root.groupRow)
                delegate: Rectangle {
                    id: childRow
                    required property var model
                    required property int index
                    width: groupColumn.width
                    height: Kirigami.Units.gridUnit * 2
                    radius: root.cfg.highlightRadius
                    color: childMouse.containsMouse
                        ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                        : "transparent"

                    Rectangle {
                        visible: childRow.model.IsActive === true
                        width: 3
                        height: parent.height * 0.5
                        radius: 1.5
                        color: root.accent
                        anchors.left: parent.left
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Kirigami.Units.largeSpacing
                        anchors.rightMargin: Kirigami.Units.smallSpacing
                        spacing: Kirigami.Units.smallSpacing
                        Kirigami.Icon {
                            source: childRow.model.decoration
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: childRow.model.display || ""
                            elide: Text.ElideRight
                            opacity: childRow.model.IsMinimized ? 0.6 : 1
                        }
                        PlasmaComponents.ToolButton {
                            icon.name: "window-close"
                            flat: true
                            visible: childMouse.containsMouse || hovered
                            onClicked: tasksModel.requestClose(tasksModel.makeModelIndex(root.groupRow, childRow.index))
                            z: 2
                        }
                    }

                    MouseArea {
                        id: childMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: (mouse) => {
                            const idx = tasksModel.makeModelIndex(root.groupRow, childRow.index);
                            if (mouse.button === Qt.MiddleButton) {
                                tasksModel.requestClose(idx);
                                return;
                            }
                            tasksModel.requestActivate(idx);
                            groupDialog.visible = false;
                        }
                    }
                }
            }

            Column {
                id: groupColumn
                width: parent.width
                spacing: 2
                Repeater { model: groupChildren }
            }
        }
    }

    // ----------------------------------------------------------- task list

    fullRepresentation: Item {
        id: full

        Layout.fillWidth: false
        Layout.fillHeight: false
        Layout.minimumWidth: root.vertical ? 0 : root.contentLength
        Layout.preferredWidth: root.vertical ? -1 : root.contentLength
        Layout.maximumWidth: root.vertical ? Infinity : root.contentLength
        Layout.minimumHeight: root.vertical ? root.contentLength : 0
        Layout.preferredHeight: root.vertical ? root.contentLength : -1
        Layout.maximumHeight: root.vertical ? root.contentLength : Infinity

        // Drop .desktop files (e.g. from the start menu) to pin them.
        DropArea {
            anchors.fill: parent
            onDropped: (drop) => {
                if (!drop.hasUrls) return;
                for (const u of drop.urls) {
                    const s = u.toString();
                    if (s.endsWith(".desktop") || s.startsWith("applications:") || s.startsWith("preferred:")) {
                        tasksModel.requestAddLauncher(u);
                    }
                }
                drop.acceptProposedAction();
            }
        }

        ListView {
            id: taskList
            anchors.fill: parent
            orientation: root.vertical ? ListView.Vertical : ListView.Horizontal
            interactive: false
            spacing: root.cfg.spacing
            boundsBehavior: Flickable.StopAtBounds
            model: tasksModel

            displaced: Transition { NumberAnimation { properties: "x,y"; duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
            move: Transition { NumberAnimation { properties: "x,y"; duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }

            delegate: Item {
                id: task

                required property var model
                required property int index

                readonly property bool isLauncher: model.IsLauncher === true
                readonly property bool isStartup: model.IsStartup === true
                readonly property bool isActive: model.IsActive === true
                readonly property bool isGroup: model.IsGroupParent === true
                readonly property bool isRunning: !isLauncher && !isStartup
                readonly property bool attention: root.cfg.showAttention && model.IsDemandingAttention === true

                width: root.vertical ? taskList.width : root.cellLength
                height: root.vertical ? root.cellLength : taskList.height

                onXChanged: geometryTimer.restart()
                onYChanged: geometryTimer.restart()
                onIsRunningChanged: geometryTimer.restart()
                Component.onCompleted: geometryTimer.restart()

                Timer {
                    id: geometryTimer
                    interval: 300
                    onTriggered: root.publishGeometry(task, task.index)
                }

                // ---- рамка штатной кнопки: спрайт widgets/tasks из темы,
                // префиксы — как в Task.qml таскменеджера (normal/hover/focus/…)
                KSvg.FrameSvgItem {
                    id: frame
                    anchors.fill: parent
                    imagePath: "widgets/tasks"
                    property string basePrefix: model.IsDemandingAttention ? "attention"
                        : task.isActive ? "focus" : model.IsMinimized ? "minimized" : "normal"
                    property bool isHovered: mouse.containsMouse && root.cfg.hoverHighlight
                    prefix: isHovered ? root.taskPrefixHovered(basePrefix) : root.taskPrefix(basePrefix)
                }

                // ---- attention: пульс поверх рамки — в пределах заливки спрайта
                Rectangle {
                    id: bg
                    anchors.fill: parent
                    anchors.leftMargin: frame.margins.left
                    anchors.rightMargin: frame.margins.right
                    anchors.topMargin: frame.margins.top
                    anchors.bottomMargin: frame.margins.bottom
                    radius: root.cfg.highlightRadius
                    visible: task.attention
                    color: root.attentionColor
                    opacity: attentionPulse.value
                    Behavior on opacity { enabled: !task.attention; NumberAnimation { duration: Kirigami.Units.shortDuration } }

                    QtObject {
                        id: attentionPulse
                        property real value: 0.25
                    }
                    SequentialAnimation {
                        running: task.attention
                        loops: Animation.Infinite
                        NumberAnimation { target: attentionPulse; property: "value"; from: 0.12; to: 0.35; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { target: attentionPulse; property: "value"; from: 0.35; to: 0.12; duration: 700; easing.type: Easing.InOutSine }
                    }
                }

                // ---- icon
                Kirigami.Icon {
                    id: icon
                    anchors.centerIn: parent
                    width: root.iconPx
                    height: root.iconPx
                    source: task.model.decoration
                    active: false
                    opacity: task.isStartup ? 0.75 : 1
                    scale: 1

                    transform: Translate { id: bounce }

                    SequentialAnimation {
                        id: bounceAnim
                        running: task.isStartup && root.cfg.bounceOnLaunch
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) { bounce.x = 0; bounce.y = 0; }
                        NumberAnimation {
                            target: bounce; property: root.vertical ? "x" : "y"
                            to: (root.cfg.indicatorPosition === 1 ? -1 : 1) * root.thickness * 0.12
                            duration: 260; easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: bounce; property: root.vertical ? "x" : "y"
                            to: 0; duration: 260; easing.type: Easing.InQuad
                        }
                        PauseAnimation { duration: 200 }
                    }
                }

                // ---- индикатор группы: бейдж с числом окон сверху по центру
                Badge {
                    count: task.model.ChildCount || 0
                    visible: task.isGroup
                    anchors {
                        top: parent.top
                        topMargin: 1
                        horizontalCenter: root.vertical ? undefined : icon.horizontalCenter
                        left: root.vertical ? parent.left : undefined
                        leftMargin: 1
                        verticalCenter: root.vertical ? icon.verticalCenter : undefined
                    }
                }

                // ---- indicator
                Rectangle {
                    id: indicator
                    readonly property int style: root.cfg.indicatorStyle      // 0 pill, 1 line, 2 dot, 3 none
                    readonly property bool atStart: root.cfg.indicatorPosition === 0  // top (or left)
                    readonly property real edgeMargin: style === 1 ? 0 : Math.max(1, Math.round(root.thickness * 0.05))
                    readonly property real thick: style === 2 ? 5 : 3
                    readonly property real len: {
                        const along = root.vertical ? task.height : task.width;
                        if (style === 1) return along - 8;
                        if (style === 2) return 5;
                        return task.isActive ? Math.round(along * 0.36) : Math.round(along * 0.14);
                    }

                    visible: style !== 3 && (task.isActive || task.attention
                             || (task.isRunning && root.cfg.showRunningIndicator))
                    radius: thick / 2
                    color: task.attention ? root.attentionColor
                         : task.isActive ? root.accent
                         : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.55)

                    width: root.vertical ? thick : len
                    height: root.vertical ? len : thick
                    x: root.vertical ? (atStart ? edgeMargin : task.width - width - edgeMargin)
                                     : (task.width - width) / 2
                    y: root.vertical ? (task.height - height) / 2
                                     : (atStart ? edgeMargin : task.height - height - edgeMargin)

                    Behavior on width { NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                }

                // ---- tooltip
                PlasmaCore.ToolTipArea {
                    anchors.fill: parent
                    active: root.cfg.showTooltips && !mouse.pressed && !mouse.dragging
                            && !groupDialog.visible && !root.menuOpen
                    mainText: task.isGroup ? (task.model.AppName || task.model.display || "")
                                           : (task.model.display || task.model.AppName || "")
                    subText: task.isGroup ? i18np("%1 window", "%1 windows", task.model.ChildCount || 0)
                           : (task.isLauncher ? (task.model.GenericName || "") : "")
                    location: Plasmoid.location

                    // ---- input
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                        property point pressPos
                        property bool dragging: false
                        property real wheelDelta: 0

                        onPressed: (m) => {
                            pressPos = Qt.point(m.x, m.y);
                            dragging = false;
                        }

                        onPositionChanged: (m) => {
                            if (!pressed || !(pressedButtons & Qt.LeftButton)) return;
                            if (tasksModel.sortMode !== TaskManager.TasksModel.SortManual) return;
                            if (!dragging) {
                                const dx = m.x - pressPos.x, dy = m.y - pressPos.y;
                                if (Math.sqrt(dx * dx + dy * dy) < Qt.styleHints.startDragDistance) return;
                                dragging = true;
                            }
                            const p = mapToItem(taskList.contentItem, m.x, m.y);
                            const target = taskList.indexAt(p.x, p.y);
                            if (target >= 0 && target !== task.index) {
                                tasksModel.move(task.index, target);
                            }
                        }

                        onReleased: {
                            if (dragging) {
                                tasksModel.syncLaunchers();
                            }
                        }

                        onClicked: (m) => {
                            if (dragging) {
                                dragging = false;
                                return;
                            }
                            const idx = tasksModel.makeModelIndex(task.index);

                            if (m.button === Qt.RightButton) {
                                root.openContextMenu(task);
                                return;
                            }

                            if (m.button === Qt.MiddleButton) {
                                switch (root.cfg.middleClick) {
                                case 1: tasksModel.requestNewInstance(idx); break;
                                case 2: if (!task.isLauncher) tasksModel.requestClose(idx); break;
                                case 3: if (!task.isLauncher && !task.isGroup) tasksModel.requestToggleMinimized(idx); break;
                                }
                                return;
                            }

                            // Left button
                            if (m.modifiers & Qt.ShiftModifier) {
                                tasksModel.requestNewInstance(idx);
                                return;
                            }
                            if (task.isLauncher || task.isStartup) {
                                tasksModel.requestActivate(idx);
                                return;
                            }
                            if (task.isGroup) {
                                if (root.cfg.groupClick === 1) root.cycleGroup(task.index);
                                else root.toggleGroupDialog(task);
                                return;
                            }
                            if (task.isActive && root.cfg.minimizeActiveOnClick) {
                                tasksModel.requestToggleMinimized(idx);
                            } else {
                                tasksModel.requestActivate(idx);
                            }
                        }

                        onWheel: (w) => {
                            if (!root.cfg.wheelCycles) { w.accepted = false; return; }
                            wheelDelta += w.angleDelta.y !== 0 ? w.angleDelta.y : w.angleDelta.x;
                            while (Math.abs(wheelDelta) >= 120) {
                                root.cycleTasks(wheelDelta > 0 ? -1 : 1);
                                wheelDelta += wheelDelta > 0 ? -120 : 120;
                            }
                        }
                    }
                }
            }
        }
    }
}
