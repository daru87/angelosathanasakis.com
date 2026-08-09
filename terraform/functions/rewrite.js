// CloudFront Function, viewer request.
//
// default_root_object only applies to the distribution root, so /el/ would
// return the S3 403 (rewritten to our 404) rather than /el/index.html. This
// appends the index file for directory-style requests, which is what makes
// the Greek tree reachable at a real URL instead of /el/index.html.
//
// Runs on 2M free invocations per month, so this costs nothing at this traffic.

function handler(event) {
    var request = event.request;
    var uri = request.uri;

    if (uri.endsWith('/')) {
        request.uri = uri + 'index.html';
    } else if (!uri.split('/').pop().includes('.')) {
        // Extensionless path such as /el. Normalise to /el/index.html.
        request.uri = uri + '/index.html';
    }

    return request;
}
