// Viewer request. A private S3 origin has no index documents of its own, so:
//   /blog/  -> serves /blog/index.html
//   /tetris -> 301 to /tetris/, so the app's relative asset paths resolve under /tetris/
// Paths whose last segment has a dot (app.js, style.css) pass through unchanged.
function handler(event) {
  var request = event.request;
  var uri = request.uri;

  if (uri.endsWith('/')) {
    request.uri = uri + 'index.html';
    return request;
  }

  if (!uri.split('/').pop().includes('.')) {
    var qs = Object.keys(request.querystring).map(function (k) {
      var v = request.querystring[k];
      return v.multiValue
        ? v.multiValue.map(function (m) { return k + '=' + m.value; }).join('&')
        : k + '=' + v.value;
    }).join('&');

    return {
      statusCode: 301,
      statusDescription: 'Moved Permanently',
      headers: { location: { value: uri + '/' + (qs ? '?' + qs : '') } },
    };
  }

  return request;
}
