pragma Singleton
import QtQuick 2.15
import "query-core.mjs" as QueryCore

QtObject {
    id: root

    property var client: null
    property var mounted: null
    property var timers: ({})

    // On the web, TanStack Query refetches when a hidden page is visible again.
    property Connections application: Connections {
        target: Qt.application

        function onStateChanged() {
            QueryCore.focusManager.setFocused(Qt.application.state === Qt.ApplicationActive || Qt.application.state === Qt.ApplicationInactive);
        }
    }

    property Component timer: Component {
        Timer {
            property int handle

            running: true
            onTriggered: {
                root.stopTimer(handle);
                QueryCore.fireHostTimer(handle);
            }
        }
    }

    function stopTimer(handle) {
        if (root.timers[handle] === undefined) return;
        root.timers[handle].destroy();
        delete root.timers[handle];
    }

    function mount() {
        if (root.client === root.mounted) return;
        if (root.mounted) root.mounted.unmount();
        root.mounted = root.client;
        if (root.mounted) root.mounted.mount();
    }

    onClientChanged: mount()

    Component.onCompleted: {
        QueryCore.installHostTimers({
            start: function (handle, delay) {
                // A QML timer keeps its interval in 32 bits. The timers of a browser have the same limit.
                root.timers[handle] = root.timer.createObject(root, { handle: handle, interval: Math.min(delay, 2147483647) });
            },
            stop: root.stopTimer
        });
        if (!root.client) root.client = new QueryCore.QueryClient();
    }
}
