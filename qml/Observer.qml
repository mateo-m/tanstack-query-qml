import QtQuick 2.15
import "."

QtObject {
    id: root

    property var options: ({})
    property var client: TanStackQuery.client
    property var createObserver
    property alias observer: inner.observer

    // An app can add its own properties to a component, and a property such as `start` would replace a function with that name. So all other names of this file are in one object.
    property QtObject internals: QtObject {
        id: inner

        property var observer: null
        property var subscription: null
        property var applied: ({})
        property bool isApplying: false
        // The observer has a result that the app did not get, because a change was on its way.
        property bool isBehind: false
        // The calls of the app that wait for a change, in their order.
        property var calls: []

        function start() {
            if (!subscription) subscription = TanStackQuery.createSubscription(inner);
            apply();
        }

        // The functions of the components use this. QML changes `client` and `options` one after the other, so a call in the middle of a change waits until the app is done, and then uses the new values.
        function call(action) {
            if (calls.length === 0 && !isApplying && !isChanged()) return action(observer);

            return new Promise(function (resolve, reject) {
                calls.push({ action: action, resolve: resolve, reject: reject });
                if (calls.length === 1) Promise.resolve().then(runCalls);
            });
        }

        function runCalls() {
            while (calls.length > 0) {
                try {
                    start();
                    // The app changed something again in the middle of the change.
                    if (isChanged()) {
                        Promise.resolve().then(runCalls);
                        return;
                    }
                    calls[0].resolve(calls[0].action(observer));
                } catch (error) {
                    calls[0].reject(error);
                }
                calls.shift();
            }
        }

        function isChanged() { return applied.client !== root.client || applied.options !== root.options; }

        // QML changes `client` and `options` one after the other, and the library can call the app in the middle of a change. So the changes wait, and this function then uses all of them at once.
        function apply() {
            if (isApplying) return;
            // The app can take a change back before it happens here.
            if (!isChanged()) {
                if (isBehind) show();
                return;
            }
            var last = applied;
            var isDone = false;

            isApplying = true;
            applied = { client: root.client, options: root.options };
            try {
                // With a subscription, new options can start a request.
                if (last.client !== applied.client || applied.options.subscribed === false) subscription.close();
                if (last.client !== applied.client) observer = root.createObserver(applied.client, applied.options);
                else observer.setOptions(applied.options);
                if (applied.options.subscribed !== false) subscription.open(applied.client, observer, listen);
                isDone = true;
            } finally {
                isApplying = false;
                // An error in code of the app stops the change in the middle, so the next change or call starts from the beginning.
                if (!isDone) applied = {};
            }
            listen();
        }

        // The library calls this in the middle of its own work, also during `apply`. A result that belongs to an old client or old options must not reach the app.
        function listen() {
            if (isApplying || isChanged()) isBehind = true;
            else show();
        }

        // Each property changes alone. This sequence keeps a binding such as `isSuccess ? data.name : ""` correct after each change.
        function rank(name, value) {
            if (/^(is|has|status$|fetchStatus$)/.test(name)) return value === false ? 2 : 1;

            return value === null || value === undefined ? 3 : 0;
        }

        function show() {
            var result = observer.getCurrentResult();

            isBehind = false;

            // The functions of the observer are functions of the components, so that the app can call them before this object starts.
            var names = Object.keys(result)
                .filter(function (name) { return !(name in observer) && !Object.is(root[name], result[name]); })
                .sort(function (one, other) { return rank(one, result[one]) - rank(other, result[other]); });

            for (var index = 0; index < names.length; index++) {
                root[names[index]] = result[names[index]];
                // A handler of the app can change the options or the result.
                if (isChanged()) {
                    isBehind = true;
                    return;
                }
                if (observer.getCurrentResult() !== result) return show();
            }
        }
    }

    onClientChanged: if (inner.subscription) inner.subscription.applyLater()
    onOptionsChanged: if (inner.subscription) inner.subscription.applyLater()

    Component.onCompleted: inner.start()
}
