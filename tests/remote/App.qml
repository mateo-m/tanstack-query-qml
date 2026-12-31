import QtQuick 2.15
import "../../tanstack-query"

QtObject {
    property Query query: Query {
        options: ({ queryKey: ["remote"], queryFn: () => Promise.resolve("over HTTP") })
    }
}
