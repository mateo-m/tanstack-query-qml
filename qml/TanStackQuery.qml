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

        function onStateChanged() { root.readVisibility(); }
    }

    // Listens to an observer for `owner`. When Qt destroys `owner`, it sets the property to null. With `Component.onDestruction` of `owner`, this code would run in the middle of a garbage collection when nobody holds `owner`, and Qt 5.15 can stop the app there.
    property Component subscription: Component {
        QtObject {
            property QtObject owner
            property var current: null

            function open(client, observer, listener) {
                if (current && current.observer === observer) return;
                var last = current;
                var own = { observer: observer, release: null };

                current = own;
                if (last && last.release) last.release();
                // The end of the last subscription can cancel a request, and the app can then choose another client.
                if (current !== own) return;
                client.mount();
                var unsubscribe = observer.subscribe(listener);

                own.release = function () {
                    unsubscribe();
                    client.unmount();
                };
                // The app can choose another client while the library subscribes.
                if (current !== own) own.release();
            }

            function close() {
                var last = current;

                current = null;
                if (last && last.release) last.release();
            }

            onOwnerChanged: {
                if (owner) return;
                close();
                destroy();
            }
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

    // Qt 6.12 stops the app when a file gives a singleton to `createObject` by the name of its type.
    function createSubscription(owner) { return root.subscription.createObject(root, { owner: owner }); }

    function readVisibility() {
        QueryCore.focusManager.setFocused(Qt.application.state === Qt.ApplicationActive || Qt.application.state === Qt.ApplicationInactive);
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
        readVisibility();
        if (!root.client) root.client = new QueryCore.QueryClient();
    }
}
