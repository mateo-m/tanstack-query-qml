import QtQuick 2.15
import QtTest 1.15
import "../example" as Example
import "server.js" as Server

Item {
    id: root

    Component { id: pages; Example.Books {} }

    TestCase {
        name: "Example"

        function test_example() {
            const page = createTemporaryObject(pages, root, { address: Server.address + "/books.json" });

            compare(page.shownText, "Loading…");
            tryCompare(page, "shownText", "Emma\nPersuasion");
            page.address = Server.address + "/none.json";
            tryCompare(page, "shownText", "The server answered 404.", 20000);
        }
    }
}
