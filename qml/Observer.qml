import QtQuick 2.15
import "."

QtObject {
    id: root

    property var options: ({})
    property var client: TanStackQuery.client
    property var observer: null
    property var createObserver
    property var unsubscribe: null
    property bool isComplete: false

    function start() {
        // This variable keeps the object alive while it listens. Without it, Qt 5.15 can run the code below for `onDestruction` in the middle of a garbage collection, and the app stops.
        var self = root;

        stop();
        observer = createObserver(client, options);
        unsubscribe = observer.subscribe(function (result) { self.show(result); });
        show(observer.getCurrentResult());
    }

    function stop() {
        if (unsubscribe) unsubscribe();
        unsubscribe = null;
    }

    // Each property changes alone. This sequence keeps a binding such as `isSuccess ? data.name : ""` correct after each change.
    function rank(name, value) {
        if (/^(is|has|status$|fetchStatus$)/.test(name)) return value === false ? 2 : 1;

        return value === null || value === undefined ? 3 : 0;
    }

    function show(result) {
        Object.keys(result)
            .filter(function (name) { return name !== "mutate" && root[name] !== result[name]; })
            .sort(function (one, other) { return rank(one, result[one]) - rank(other, result[other]); })
            .forEach(function (name) { root[name] = result[name]; });
    }

    onClientChanged: if (isComplete) start()
    onOptionsChanged: {
        if (!isComplete) return;
        observer.setOptions(options);
        show(observer.getCurrentResult());
    }

    Component.onCompleted: {
        isComplete = true;
        start();
    }
    Component.onDestruction: stop()
}
