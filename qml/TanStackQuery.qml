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
            property var release: null
            // The time of the first change that waits.
            property real since: 0

            // A change can come right before the app removes the owner, and nobody needs its request then. Qt removes the owner in the next step of the event loop, so this waits for the step after it.
            property Timer later: Timer {
                interval: 0
                onTriggered: {
                    // A call of the app can use the change before this.
                    if (since === 0) return;
                    since = 0;
                    if (owner) owner.apply();
                }
            }

            function applyLater() {
                if (since === 0) since = Date.now();
                // A second change starts the whole wait again. An app that changes all the time still gets a result in each frame.
                else if (Date.now() - since > 16) return;
                later.stop();
                Qt.callLater(later.restart);
            }

            function open(client, observer, listener) {
                if (release) return;
                var unsubscribe = null;

                release = function () {
                    try {
                        // Without this function, an error in code of the app stopped `subscribe` in the middle.
                        if (unsubscribe) unsubscribe();
                        else if (observer.destroy) observer.destroy();
                    } finally {
                        client.unmount();
                    }
                };
                client.mount();
                try {
                    unsubscribe = observer.subscribe(listener);
                } finally {
                    if (!unsubscribe) close();
                }
                // The app can remove the owner while the library subscribes.
                if (!owner) close();
            }

            function close() {
                var last = release;

                release = null;
                if (last) last();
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
