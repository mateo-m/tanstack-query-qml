import QtQuick 2.15
import "."

QtObject {
    property var client

    onClientChanged: if (client) TanStackQuery.client = client
}
