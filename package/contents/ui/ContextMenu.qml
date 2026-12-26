/*
    SPDX-FileCopyrightText: 2012-2016 Eike Hein <hein@kde.org>
    SPDX-License-Identifier: GPL-2.0-or-later

    Ported from the stock task manager's ContextMenu.qml (plasma-desktop).
    Dynamic Places/Actions sections and MPRIS controls (C++ backend of the
    stock applet) are not included.
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.taskmanager as TaskManager

PlasmaExtras.Menu {
    id: menu

    required property var menuTasksModel
    required property var menuTasksRoot
    required property var modelIndex
    required property var menuVirtualDesktopInfo
    required property var menuActivityInfo

    readonly property var atm: TaskManager.AbstractTasksModel

    placement: {
        if (Plasmoid.location === PlasmaCore.Types.LeftEdge) {
            return PlasmaExtras.Menu.RightPosedTopAlignedPopup;
        } else if (Plasmoid.location === PlasmaCore.Types.TopEdge) {
            return PlasmaExtras.Menu.BottomPosedLeftAlignedPopup;
        } else if (Plasmoid.location === PlasmaCore.Types.RightEdge) {
            return PlasmaExtras.Menu.LeftPosedTopAlignedPopup;
        } else {
            return PlasmaExtras.Menu.TopPosedLeftAlignedPopup;
        }
    }

    minimumWidth: (visualParent as Item).width

    onStatusChanged: {
        if (visualParent && get(TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon).toString() !== "" && status === PlasmaExtras.Menu.Open) {
            activitiesDesktopsMenu.refresh();
        } else if (status === PlasmaExtras.Menu.Closed) {
            menu.menuTasksRoot.menuOpen = false;
            menu.destroy();
        }
    }

    function get(modelProp: int): var {
        return menuTasksModel.data(modelIndex, modelProp)
    }

    function show(): void {
        Plasmoid.contextualActionsAboutToShow();
        openRelative();
    }

    function newMenuItem(parent: QtObject): PlasmaExtras.MenuItem {
        return Qt.createQmlObject(`
            import org.kde.plasma.extras as PlasmaExtras
            PlasmaExtras.MenuItem {}
        `, parent) as PlasmaExtras.MenuItem;
    }

    function newSeparator(parent: QtObject): PlasmaExtras.MenuItem {
        return Qt.createQmlObject(`
            import org.kde.plasma.extras as PlasmaExtras
            PlasmaExtras.MenuItem { separator: true }
            `, parent) as PlasmaExtras.MenuItem;
    }

    function forEachChildTask(callback) {
        const childCount = menuTasksModel.rowCount(modelIndex);
        if (childCount > 0) {
            for (let i = 0; i < childCount; ++i) {
                callback(menuTasksModel.makeModelIndex(modelIndex.row, i));
            }
        } else {
            callback(modelIndex);
        }
    }

    PlasmaExtras.MenuItem {
        id: startNewInstanceItem
        visible: menu.get(TaskManager.AbstractTasksModel.CanLaunchNewInstance)
        text: i18nc("action:inmenu", "Open New Window")
        icon: "window-new"
        onClicked: menuTasksModel.requestNewInstance(menu.modelIndex)
    }

    PlasmaExtras.MenuItem {
        id: virtualDesktopsMenuItem
        visible: menuVirtualDesktopInfo.numberOfDesktops > 1
            && (menu.visualParent && !menu.get(TaskManager.AbstractTasksModel.IsLauncher)
            && !menu.get(TaskManager.AbstractTasksModel.IsStartup)
            && menu.get(TaskManager.AbstractTasksModel.IsVirtualDesktopsChangeable))
        enabled: visible
        text: i18nc("action:inmenu", "Move to &Desktop")
        icon: "virtual-desktops"

        readonly property Connections virtualDesktopsMenuConnections: Connections {
            target: menu.menuVirtualDesktopInfo
            function onNumberOfDesktopsChanged(): void {
                Qt.callLater(virtualDesktopsMenu.refresh);
            }
            function onDesktopIdsChanged(): void {
                Qt.callLater(virtualDesktopsMenu.refresh);
            }
            function onDesktopNamesChanged(): void {
                Qt.callLater(virtualDesktopsMenu.refresh);
            }
        }

        readonly property PlasmaExtras.Menu _virtualDesktopsMenu: PlasmaExtras.Menu {
            id: virtualDesktopsMenu
            visualParent: virtualDesktopsMenuItem.action

            function refresh(): void {
                clearMenuItems();
                if (menu.menuVirtualDesktopInfo.numberOfDesktops <= 1 || !virtualDesktopsMenuItem.enabled) {
                    return;
                }
                let menuItem = menu.newMenuItem(virtualDesktopsMenu);
                menuItem.text = i18nc("action:inmenu", "Move &To Current Desktop");
                menuItem.enabled = Qt.binding(() => {
                    if (!menu.visualParent) {
                        return false;
                    }
                    let isAnyTaskNotOnCurrentDesktop = false;
                    menu.forEachChildTask(childIndex => {
                        const screenGeometry = menu.menuTasksModel.data(childIndex, TaskManager.AbstractTasksModel.ScreenGeometry);
                        const currentDesktop = menu.menuVirtualDesktopInfo.currentDesktopByScreenGeometry(screenGeometry);
                        isAnyTaskNotOnCurrentDesktop = isAnyTaskNotOnCurrentDesktop
                            || menu.menuTasksModel.data(childIndex, TaskManager.AbstractTasksModel.VirtualDesktops).indexOf(currentDesktop) === -1;
                    });
                    return isAnyTaskNotOnCurrentDesktop;
                });
                menuItem.clicked.connect(() => {
                    menu.forEachChildTask(childIndex => {
                        menu.menuTasksModel.requestVirtualDesktops(childIndex,
                            [menu.menuVirtualDesktopInfo.currentDesktopByScreenGeometry(menu.menuTasksModel.data(childIndex, TaskManager.AbstractTasksModel.ScreenGeometry))]);
                    });
                });

                menuItem = menu.newMenuItem(virtualDesktopsMenu);
                menuItem.text = i18nc("action:inmenu", "&All Desktops");
                menuItem.checkable = true;
                menuItem.checked = Qt.binding(() => {
                    return menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsOnAllVirtualDesktops);
                });
                menuItem.clicked.connect(() => {
                    menu.menuTasksModel.requestVirtualDesktops(menu.modelIndex, []);
                });

                menu.newSeparator(virtualDesktopsMenu);

                for (let i = 0; i < menu.menuVirtualDesktopInfo.desktopNames.length; ++i) {
                    menuItem = menu.newMenuItem(virtualDesktopsMenu);
                    menuItem.text = menu.menuVirtualDesktopInfo.desktopNames[i];
                    menuItem.checkable = true;
                    menuItem.checked = Qt.binding((i => {
                        return () => menu.visualParent
                            && menu.get(TaskManager.AbstractTasksModel.VirtualDesktops).indexOf(menu.menuVirtualDesktopInfo.desktopIds[i]) > -1;
                    })(i));
                    menuItem.clicked.connect((i => {
                        return () => menu.menuTasksModel.requestVirtualDesktops(menu.modelIndex, [menu.menuVirtualDesktopInfo.desktopIds[i]]);
                    })(i));
                }

                menu.newSeparator(virtualDesktopsMenu);

                menuItem = menu.newMenuItem(virtualDesktopsMenu);
                menuItem.text = i18nc("action:inmenu", "&New Desktop");
                menuItem.icon = "list-add";
                menuItem.clicked.connect(() => {
                    menu.menuTasksModel.requestNewVirtualDesktop(menu.modelIndex);
                });
            }

            Component.onCompleted: refresh()
        }
    }

    PlasmaExtras.MenuItem {
        id: activitiesDesktopsMenuItem
        visible: menuActivityInfo.numberOfRunningActivities > 1
            && (menu.visualParent && !menu.get(TaskManager.AbstractTasksModel.IsLauncher)
            && !menu.get(TaskManager.AbstractTasksModel.IsStartup))
        enabled: visible
        text: i18nc("action:inmenu", "Show in &Activities")
        icon: "activities"

        readonly property Connections activityInfoConnections: Connections {
            target: menu.menuActivityInfo
            function onNumberOfRunningActivitiesChanged(): void {
                activitiesDesktopsMenu.refresh()
            }
        }

        readonly property PlasmaExtras.Menu _activitiesDesktopsMenu: PlasmaExtras.Menu {
            id: activitiesDesktopsMenu
            visualParent: activitiesDesktopsMenuItem.action

            function refresh(): void {
                clearMenuItems();
                if (menu.menuActivityInfo.numberOfRunningActivities <= 1) {
                    return;
                }
                let menuItem = menu.newMenuItem(activitiesDesktopsMenu);
                menuItem.text = i18nc("action:inmenu", "Add To Current Activity");
                menuItem.enabled = Qt.binding(() => {
                    return menu.visualParent && menu.get(TaskManager.AbstractTasksModel.Activities).length > 0
                        && menu.get(TaskManager.AbstractTasksModel.Activities).indexOf(menu.menuActivityInfo.currentActivity) < 0;
                });
                menuItem.clicked.connect(() => {
                    menu.menuTasksModel.requestActivities(menu.modelIndex,
                        menu.get(TaskManager.AbstractTasksModel.Activities).concat(menu.menuActivityInfo.currentActivity));
                });

                menuItem = menu.newMenuItem(activitiesDesktopsMenu);
                menuItem.text = i18nc("action:inmenu", "All Activities");
                menuItem.checkable = true;
                menuItem.checked = Qt.binding(() => {
                    return menu.visualParent && menu.get(TaskManager.AbstractTasksModel.Activities).length === 0;
                });
                menuItem.toggled.connect(checked => {
                    let newActivities = []; // will cast to an empty QStringList i.e all activities
                    if (!checked) {
                        newActivities = [menu.menuActivityInfo.currentActivity];
                    }
                    menu.menuTasksModel.requestActivities(menu.modelIndex, newActivities);
                });

                menu.newSeparator(activitiesDesktopsMenu);

                const runningActivities = menu.menuActivityInfo.runningActivities();
                for (let i = 0; i < runningActivities.length; ++i) {
                    const activityId = runningActivities[i];
                    menuItem = menu.newMenuItem(activitiesDesktopsMenu);
                    menuItem.text = menu.menuActivityInfo.activityName(runningActivities[i]);
                    menuItem.icon = menu.menuActivityInfo.activityIcon(runningActivities[i]);
                    menuItem.checkable = true;
                    menuItem.checked = Qt.binding((activityId => {
                        return () => menu.visualParent
                            && menu.get(TaskManager.AbstractTasksModel.Activities).indexOf(activityId) >= 0;
                    })(activityId));
                    menuItem.toggled.connect((activityId => {
                        return checked => {
                            let newActivities = menu.get(TaskManager.AbstractTasksModel.Activities);
                            if (checked) {
                                newActivities = newActivities.concat(activityId);
                            } else {
                                const index = newActivities.indexOf(activityId);
                                if (index < 0) {
                                    return;
                                }
                                newActivities.splice(index, 1);
                            }
                            return menu.menuTasksModel.requestActivities(menu.modelIndex, newActivities);
                        };
                    })(activityId));
                }

                menu.newSeparator(activitiesDesktopsMenu);

                for (let i = 0; i < runningActivities.length; ++i) {
                    const activityId = runningActivities[i];
                    const onActivities = menu.get(TaskManager.AbstractTasksModel.Activities);
                    if (onActivities.length === 1 && onActivities[0] === activityId) {
                        continue;
                    }
                    menuItem = menu.newMenuItem(activitiesDesktopsMenu);
                    menuItem.text = i18nc("action:inmenu", "Move to %1", menu.menuActivityInfo.activityName(activityId))
                    menuItem.icon = menu.menuActivityInfo.activityIcon(activityId)
                    menuItem.clicked.connect((activityId => {
                        return () => menu.menuTasksModel.requestActivities(menu.modelIndex, [activityId]);
                    })(activityId));
                }

                menu.newSeparator(activitiesDesktopsMenu);
            }

            Component.onCompleted: refresh()
        }
    }

    PlasmaExtras.MenuItem {
        id: launcherToggleAction
        visible: menu.visualParent
            && !menu.get(TaskManager.AbstractTasksModel.IsLauncher)
            && !menu.get(TaskManager.AbstractTasksModel.IsStartup)
            && Plasmoid.immutability !== PlasmaCore.Types.SystemImmutable
            && (menuActivityInfo.numberOfRunningActivities < 2)
            && !doesBelongToCurrentActivity()
        enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon).toString() !== ""
        text: i18nc("action:inmenu", "&Pin to Task Manager")
        icon: "window-pin"

        function doesBelongToCurrentActivity(): bool {
            return menu.menuTasksModel.launcherActivities(menu.get(TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon))
                .some(activity => activity === menu.menuActivityInfo.currentActivity || activity === menu.menuActivityInfo.nullUuid);
        }

        onClicked: {
            menu.menuTasksModel.requestAddLauncher(menu.get(TaskManager.AbstractTasksModel.LauncherUrl));
        }
    }

    PlasmaExtras.MenuItem {
        id: showLauncherInActivitiesItem
        text: i18nc("action:inmenu", "&Pin to Task Manager")
        icon: "window-pin"
        visible: menu.visualParent
            && !menu.get(TaskManager.AbstractTasksModel.IsStartup)
            && Plasmoid.immutability !== PlasmaCore.Types.SystemImmutable
            && (menuActivityInfo.numberOfRunningActivities >= 2)

        readonly property PlasmaExtras.Menu _activitiesLaunchersMenu: PlasmaExtras.Menu {
            id: activitiesLaunchersMenu
            visualParent: showLauncherInActivitiesItem.action

            function refresh(): void {
                clearMenuItems();
                if (menu.visualParent === null) return;
                const createNewItem = (id, title, iconName, url, activities) => {
                    const result = menu.newMenuItem(activitiesLaunchersMenu);
                    result.text = title;
                    result.icon = iconName;
                    result.visible = true;
                    result.checkable = true;
                    result.checked = activities.some(activity => activity === id);
                    result.clicked.connect(() => {
                        if (result.checked) {
                            menu.menuTasksModel.requestAddLauncherToActivity(url, id);
                        } else {
                            menu.menuTasksModel.requestRemoveLauncherFromActivity(url, id);
                        }
                    });
                    return result;
                };
                const url = menu.get(TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon);
                const activities = menu.menuTasksModel.launcherActivities(url);
                createNewItem(menu.menuActivityInfo.nullUuid, i18nc("action:inmenu", "On All Activities"), "", url, activities);
                if (menu.menuActivityInfo.numberOfRunningActivities <= 1) {
                    return;
                }
                createNewItem(menu.menuActivityInfo.currentActivity, i18nc("action:inmenu", "On The Current Activity"),
                    menu.menuActivityInfo.activityIcon(menu.menuActivityInfo.currentActivity), url, activities);
                menu.newSeparator(activitiesLaunchersMenu);
                menu.menuActivityInfo.runningActivities()
                    .forEach(id => {
                        createNewItem(id, menu.menuActivityInfo.activityName(id), menu.menuActivityInfo.activityIcon(id), url, activities);
                    });
            }

            Component.onCompleted: {
                menu.visualParentChanged.connect(refresh);
                refresh();
            }
        }
    }

    PlasmaExtras.MenuItem {
        visible: (menu.visualParent
                && menu.get(TaskManager.AbstractTasksModel.IsStartup) !== true
                && Plasmoid.immutability !== PlasmaCore.Types.SystemImmutable
                && !launcherToggleAction.visible
                && menuActivityInfo.numberOfRunningActivities < 2)
        text: i18nc("action:inmenu", "Unpin from Task Manager")
        icon: "window-unpin"
        onClicked: {
            menu.menuTasksModel.requestRemoveLauncher(menu.get(TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon));
        }
    }

    PlasmaExtras.MenuItem {
        id: moreActionsMenuItem
        visible: (menu.visualParent && !menu.get(TaskManager.AbstractTasksModel.IsLauncher) && !menu.get(TaskManager.AbstractTasksModel.IsStartup))
        enabled: visible
        text: i18nc("item:inmenu opens submenu", "More")
        icon: "view-more-symbolic"

        readonly property PlasmaExtras.Menu moreMenu: PlasmaExtras.Menu {
            visualParent: moreActionsMenuItem.action

            PlasmaExtras.MenuItem {
                enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsMovable)
                text: i18nc("action:inmenu", "&Move")
                icon: "transform-move"
                onClicked: menu.menuTasksModel.requestMove(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsResizable)
                text: i18nc("action:inmenu", "Re&size")
                icon: "transform-scale"
                onClicked: menu.menuTasksModel.requestResize(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsMaximizable)
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsMaximized)
                text: i18nc("action:inmenu", "Ma&ximize")
                icon: "window-maximize"
                onClicked: menu.menuTasksModel.requestToggleMaximized(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsMinimizable)
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsMinimized)
                text: i18nc("action:inmenu", "Mi&nimize")
                icon: "window-minimize"
                onClicked: menu.menuTasksModel.requestToggleMinimized(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsKeepAbove)
                text: i18nc("action:inmenu", "Keep &Above Others")
                icon: "window-keep-above"
                onClicked: menu.menuTasksModel.requestToggleKeepAbove(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsKeepBelow)
                text: i18nc("action:inmenu", "Keep &Below Others")
                icon: "window-keep-below"
                onClicked: menu.menuTasksModel.requestToggleKeepBelow(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsFullScreenable)
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsFullScreen)
                text: i18nc("action:inmenu", "&Fullscreen")
                icon: "view-fullscreen"
                onClicked: menu.menuTasksModel.requestToggleFullScreen(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.CanSetNoBoder)
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.HasNoBorder)
                text: i18nc("@action:inmenu", "&No Titlebar and Frame")
                icon: "edit-none-border"
                onClicked: menu.menuTasksModel.requestToggleNoBorder(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                enabled: menu.visualParent
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsExcludedFromCapture)
                visible: Qt.platform.pluginName === "wayland"
                text: i18nc("@action:inmenu", "&Hide from Screencast")
                icon: "view-private"
                onClicked: menu.menuTasksModel.requestToggleExcludeFromCapture(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                separator: true
            }
            PlasmaExtras.MenuItem {
                visible: (menu.menuTasksRoot.cfg.groupMode !== 0) && menu.get(TaskManager.AbstractTasksModel.IsWindow)
                checkable: true
                checked: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsGroupable)
                text: i18nc("@option:check inmenu", "Allow this program to be grouped")
                icon: "view-group"
                onClicked: menu.menuTasksModel.requestToggleGrouping(menu.modelIndex)
            }
        }
    }

    PlasmaExtras.MenuItem { separator: true }

    PlasmaExtras.MenuItem {
        property PlasmaCore.Action configureAction: null
        enabled: configureAction && configureAction.enabled
        visible: configureAction && configureAction.visible
        text: configureAction ? configureAction.text : ""
        icon: configureAction ? configureAction.icon : ""
        onClicked: configureAction.trigger()
        Component.onCompleted: configureAction = Plasmoid.internalAction("configure")
    }

    PlasmaExtras.MenuItem {
        property PlasmaCore.Action editModeAction: null
        enabled: editModeAction && editModeAction.enabled
        visible: editModeAction && editModeAction.visible
        text: editModeAction ? editModeAction.text : ""
        icon: editModeAction ? editModeAction.icon : ""
        onClicked: editModeAction.trigger()
        Component.onCompleted: editModeAction = Plasmoid.containment.internalAction("configure")
    }

    PlasmaExtras.MenuItem { separator: true }

    PlasmaExtras.MenuItem {
        id: closeWindowItem
        visible: (menu.visualParent && !menu.get(TaskManager.AbstractTasksModel.IsLauncher) && !menu.get(TaskManager.AbstractTasksModel.IsStartup))
        enabled: menu.visualParent && menu.get(TaskManager.AbstractTasksModel.IsClosable)
        text: menu.get(TaskManager.AbstractTasksModel.IsGroupParent) ? i18nc("@action:inmenu", "&Close All") : i18nc("@action:inmenu", "&Close")
        icon: "window-close"
        onClicked: {
            if (menu.menuTasksRoot.groupDialog.visible && menu.menuTasksRoot.groupTask === menu.visualParent) {
                menu.menuTasksRoot.groupDialog.visible = false;
            }
            menu.menuTasksModel.requestClose(menu.modelIndex);
        }
    }
}
