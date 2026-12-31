import QtQuick 2.15
import "tanstack-query"
import "request.js" as Request

Rectangle {
    id: page

    property string address: "https://example.org/books.json"
    readonly property alias shownText: label.text

    width: 1280
    height: 720

    Query {
        id: books

        options: ({
            queryKey: ["books", page.address],
            queryFn: () => Request.requestJson(page.address),
            staleTime: 60 * 1000
        })
    }

    Text {
        id: label

        anchors.centerIn: parent
        font.pixelSize: 32
        text: books.isPending ? "Loading…"
            : books.isError ? books.error.message
            : books.data.map((book) => book.title).join("\n")
    }
}
