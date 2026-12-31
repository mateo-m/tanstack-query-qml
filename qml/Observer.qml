import QtQuick 2.15
import "."

QtObject {
    id: root

    property var options: ({})
    property var client: TanStackQuery.client
    property var observer: null
    property var createObserver
    property var subscription: null

    // The app can call `mutate` before `Component.onCompleted` of this object.
    function start() {
        if (subscription) return;
        subscription = TanStackQuery.createSubscription(root);
        observe();
    }

    function observe() {
        var asked = { client: client, options: options };
        var created = createObserver(asked.client, asked.options);

        // The cache tells the app about a new query, and the app can then change these properties.
        if (client !== asked.client) return;
        if (options !== asked.options) return observe();
        observer = created;
        listen();
    }

    function listen() {
        if (options.subscribed === false) subscription.close();
        else subscription.open(client, observer, show);
        show();
    }

    // Each property changes alone. This sequence keeps a binding such as `isSuccess ? data.name : ""` correct after each change.
    function rank(name, value) {
        if (/^(is|has|status$|fetchStatus$)/.test(name)) return value === false ? 2 : 1;

        return value === null || value === undefined ? 3 : 0;
    }

    function show() {
        var result = observer.getCurrentResult();

        // The functions of the observer are functions of the components, so that the app can call them before this object starts.
        var names = Object.keys(result)
            .filter(function (name) { return !(name in observer) && !Object.is(root[name], result[name]); })
            .sort(function (one, other) { return rank(one, result[one]) - rank(other, result[other]); });

        for (var index = 0; index < names.length; index++) {
            root[names[index]] = result[names[index]];
            // A handler of the app can change the result.
            if (observer.getCurrentResult() !== result) return show();
        }
    }

    onClientChanged: if (subscription) observe()
    onOptionsChanged: {
        if (!observer) return;
        // With a subscription, new options can start a request.
        if (options.subscribed === false) subscription.close();
        observer.setOptions(options);
        listen();
    }

    Component.onCompleted: start()
}
