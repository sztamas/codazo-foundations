// Viewer request. A private S3 origin has no index documents of its own, so:
//   /blog/  -> serves /blog/index.html
//   /tetris -> 301 to /tetris/, so the app's relative asset paths resolve under /tetris/
// Paths whose last segment has a dot (app.js, style.css) pass through unchanged.
// And www.example.com/... -> 301 to example.com/..., so the site has one address.
function handler(event) {
  var request = event.request;
  var uri = request.uri;
  var host = request.headers.host ? request.headers.host.value : '';

  if (host.startsWith('www.')) {
    return redirect('https://' + host.slice(4) + uri + querySuffix(request.querystring));
  }

  if (uri.endsWith('/')) {
    request.uri = uri + 'index.html';
    return request;
  }

  if (!uri.split('/').pop().includes('.')) {
    return redirect(uri + '/' + querySuffix(request.querystring));
  }

  return request;
}

function redirect(location) {
  return {
    statusCode: 301,
    statusDescription: 'Moved Permanently',
    headers: { location: { value: location } },
  };
}

function querySuffix(querystring) {
  var qs = Object.keys(querystring).map(function (k) {
    var v = querystring[k];
    return v.multiValue
      ? v.multiValue.map(function (m) { return k + '=' + m.value; }).join('&')
      : k + '=' + v.value;
  }).join('&');

  return qs ? '?' + qs : '';
}
