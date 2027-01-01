import QtQuick 2.15
import "."

QtObject {
    id: root

    property var options: ({})
    property var client: TanStackQuery.client
    property var observer: null
    property var observerType

    // An app can add its own properties to a component, and a property such as `start` would replace a function with that name. So all other names of this file are in one object.
    property QtObject internals: QtObject {
        id: inner

        property var adapter: null

        // The app can call a component before the component is complete.
        function getAdapter() {
            if (!adapter) adapter = TanStackQuery.createAdapter(root);

            return adapter;
        }
    }

    onClientChanged: inner.getAdapter().change()
    onOptionsChanged: inner.getAdapter().change()

    Component.onCompleted: inner.getAdapter().start()
}
