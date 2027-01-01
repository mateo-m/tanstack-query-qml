import QtQuick 2.15
import "."

// An app can add its own properties to a component, and a property such as `start` would replace a function with that name. So these names are in an object of their own.
QtObject {
    // `required` would take `index` and `modelData` away from the delegate around a component in Qt 5.15.
    property QtObject owner
    property var observerType
    property var adapter: null

    // The app can call a component before the component is complete.
    function getAdapter() {
        if (!adapter) adapter = TanStackQuery.createAdapter(owner, observerType);

        return adapter;
    }
}
