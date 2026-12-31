.pragma library

// QML has no `fetch`. This function returns a promise for the JSON of an address, and rejects it with an Error.
function requestJson(address) {
    return new Promise(function (resolve, reject) {
        var xhr = new XMLHttpRequest();

        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status !== 200) return reject(new Error("The server answered " + xhr.status + "."));

            try {
                resolve(JSON.parse(xhr.responseText));
            } catch (error) {
                reject(error);
            }
        };

        xhr.open("GET", address);
        xhr.send();
    });
}

function requestBooks(context) {
    return requestJson(context.queryKey[1]);
}
