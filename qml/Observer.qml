import QtQuick 2.15
import "."

QtObject {
    id: root

    property var options: ({})
    property var client: TanStackQuery.client
    property var observer: null
    property var createObserver
    property var subscription: null
    property var applied: ({})
    property bool isApplying: false
    // The observer has a result that the app did not get, because a change was on its way.
    property bool isBehind: false

    function start() {
        if (!subscription) subscription = TanStackQuery.createSubscription(root);
        apply();
    }

    // The functions of the components use this, because the app can call them before `Component.onCompleted` or right after a change. In the middle of a change there is no observer for the new values yet.
    function call(action) {
        start();

        return isApplying ? Promise.resolve().then(function () { return call(action); }) : action(observer);
    }

    function isChanged() { return applied.client !== client || applied.options !== options; }

    // QML changes `client` and `options` one after the other, and the library can call the app in the middle of a change. So the changes wait, and this function then uses all of them at once.
    function apply() {
        if (isApplying) return;
        // The app can take a change back before it happens here.
        if (!isChanged()) {
            if (isBehind) show();
            return;
        }
        var last = applied;

        isApplying = true;
        applied = { client: client, options: options };
        try {
            // With a subscription, new options can start a request.
            if (last.client !== applied.client || applied.options.subscribed === false) subscription.close();
            if (last.client !== applied.client) observer = createObserver(applied.client, applied.options);
            else observer.setOptions(applied.options);
            if (applied.options.subscribed !== false) subscription.open(applied.client, observer, listen);
        } finally {
            isApplying = false;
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

    onClientChanged: if (subscription) subscription.applyLater()
    onOptionsChanged: if (subscription) subscription.applyLater()

    Component.onCompleted: start()
}
