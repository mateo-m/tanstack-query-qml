import QtQuick 2.15
import "."

QtObject {
    property var options: ({})
    property var client: TanStackQuery.client
    property var observer: null
    property Internals internals

    onClientChanged: internals.getAdapter().change()
    onOptionsChanged: internals.getAdapter().change()

    Component.onCompleted: internals.getAdapter().start()
}
