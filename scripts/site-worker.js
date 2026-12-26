// lytmoz.com on Cloudflare: serves the site the same way GitHub Pages did.
// A request for a file that exists (admin.html, /login/index.html, a picture)
// is answered by Cloudflare directly and never reaches this code.
// This only runs when no file matches the address exactly:
//   /login/  -> login/index.html
//   /login   -> 301 to /login/  (when that folder has an index.html)
//   /admin   -> admin.html
//   anything else -> 404.html with status 404
export default {
  async fetch(request, env) {
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return new Response('Method not allowed', { status: 405, headers: { allow: 'GET, HEAD' } });
    }
    const url = new URL(request.url);
    const path = url.pathname;
    const asset = async (p) => {
      const u = new URL(url);
      u.pathname = p;
      const res = await env.ASSETS.fetch(new Request(u, request));
      return res.status === 404 ? null : res;
    };
    if (path.endsWith('/')) {
      const index = await asset(path + 'index.html');
      if (index) return index;
    } else if (!/\.[A-Za-z0-9]+$/.test(path.slice(path.lastIndexOf('/') + 1))) {
      if (await asset(path + '/index.html')) {
        url.pathname = path + '/';
        return Response.redirect(url.toString(), 301);
      }
      const page = await asset(path + '.html');
      if (page) return page;
    }
    const missing = await asset('/404.html');
    return new Response(request.method === 'HEAD' || !missing ? null : missing.body, {
      status: 404,
      headers: { 'content-type': 'text/html; charset=utf-8' },
    });
  },
};
