// Design Studio core (App 47): sizes, fonts, layer data, drawing, "Resize for all", the claims check, PDF export and
// the product cut-out maths. No screen code here, so the same file runs in HQ and in the tests.
(function (root, make) {
  if (typeof module === 'object' && module.exports) module.exports = make();
  else root.LZDesignCore = make();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  // Platform sizes (common recommendations; platforms change their rules). Same list as the MozLyt AI studio.
  var GROUPS = [
    { id: 'listing', name: 'Listing products', cat: 'listing', formats: [['jumia', 'Jumia', 1000, 1000], ['jiji', 'Jiji', 1200, 1200], ['tonaton', 'Tonaton', 1200, 1200], ['wa-catalog', 'WhatsApp Catalog', 1200, 1200], ['fb-market', 'Facebook Marketplace', 1200, 1200], ['ig-shop', 'Instagram Shop', 1080, 1080], ['amazon', 'Amazon', 2000, 2000], ['shopify', 'Shopify store', 2048, 2048]] },
    { id: 'instagram', name: 'Instagram', cat: 'post', formats: [['ig-square', 'Square post', 1080, 1080], ['ig-portrait', 'Portrait post', 1080, 1350], ['ig-story', 'Story', 1080, 1920, 'story'], ['ig-reel', 'Reel cover', 1080, 1920, 'story'], ['ig-carousel', 'Carousel slide', 1080, 1350, 'carousel']] },
    { id: 'facebook', name: 'Facebook', cat: 'post', formats: [['fb-post', 'Post', 1080, 1080], ['fb-landscape', 'Landscape post', 1200, 630], ['fb-story', 'Story', 1080, 1920, 'story'], ['fb-cover', 'Page cover', 1640, 624, 'banner']] },
    { id: 'tiktok', name: 'TikTok', cat: 'post', formats: [['tt-photo', 'Photo post', 1080, 1920, 'story'], ['tt-cover', 'Video cover', 1080, 1920, 'story'], ['tt-carousel', 'Carousel slide', 1080, 1350, 'carousel']] },
    { id: 'whatsapp', name: 'WhatsApp', cat: 'post', formats: [['wa-status', 'Status', 1080, 1920, 'story'], ['wa-item', 'Catalog item', 1200, 1200, 'listing'], ['wa-profile', 'Business profile', 640, 640]] },
    { id: 'youtube', name: 'YouTube', cat: 'thumbnail', formats: [['yt-thumb', 'Thumbnail', 1280, 720], ['yt-shorts', 'Shorts cover', 1080, 1920, 'story'], ['yt-banner', 'Channel banner', 2560, 1440, 'banner'], ['yt-community', 'Community post', 1080, 1080, 'post']] },
    { id: 'linkedin', name: 'LinkedIn', cat: 'post', formats: [['li-square', 'Square post', 1200, 1200], ['li-landscape', 'Landscape post', 1200, 627]] },
    { id: 'x', name: 'X', cat: 'post', formats: [['x-post', 'Post', 1600, 900], ['x-header', 'Header', 1500, 500, 'banner']] },
    { id: 'pinterest', name: 'Pinterest', cat: 'post', formats: [['pin', 'Pin', 1000, 1500], ['pin-square', 'Square pin', 1000, 1000]] },
    { id: 'ads', name: 'Ads & web', cat: 'ad', formats: [['ad-feed', 'Feed ad', 1080, 1080], ['ad-story', 'Story ad', 1080, 1920], ['web-banner', 'Web banner', 1200, 628, 'banner']] },
    { id: 'print', name: 'Print', cat: 'flyer', formats: [['flyer-a5', 'Flyer (A5)', 1748, 2480], ['poster-a4', 'Poster (A4)', 2480, 3508], ['poster-a3', 'Poster (A3)', 3508, 4961]] }
  ];
  var FORMATS = [];
  GROUPS.forEach(function (g) {
    g.formats.forEach(function (f) { FORMATS.push({ id: f[0], name: f[1], w: f[2], h: f[3], group: g.id, groupName: g.name, cat: f[4] || g.cat, print: g.id === 'print' }); });
  });
  function format(id) { for (var i = 0; i < FORMATS.length; i++) if (FORMATS[i].id === id) return FORMATS[i]; return null; }

  // Free fonts (Google Fonts, Open Font Licence). HQ already loads Manrope and Instrument Serif.
  var FONTS = ['Manrope', 'Montserrat', 'Poppins', 'Inter', 'Lato', 'Raleway', 'Oswald', 'Bebas Neue', 'Anton', 'Playfair Display', 'Instrument Serif', 'Roboto Slab', 'Pacifico', 'Dancing Script', 'Lobster'];
  var FONT_CSS = 'https://fonts.googleapis.com/css2?family=Montserrat:wght@400;600;800;900&family=Poppins:wght@400;600;800&family=Inter:wght@400;600;800&family=Lato:wght@400;700;900&family=Raleway:wght@400;700;900&family=Oswald:wght@400;700&family=Bebas+Neue&family=Anton&family=Playfair+Display:wght@400;700;900&family=Roboto+Slab:wght@400;700&family=Pacifico&family=Dancing+Script:wght@400;700&family=Lobster&display=swap';

  var CATEGORIES = { post: 'Post', story: 'Story', carousel: 'Carousel', flyer: 'Flyer or poster', listing: 'Listing picture', thumbnail: 'Thumbnail', banner: 'Banner or cover', ad: 'Ad', other: 'Other' };

  var seq = 0;
  function uid() { seq = (seq + 1) % 1e6; return 'l' + Date.now().toString(36) + seq.toString(36) + Math.floor(Math.random() * 1e4).toString(36); }
  function clone(o) { return JSON.parse(JSON.stringify(o)); }

  function newDoc(w, h, bg) { return { v: 1, caption: '', pages: [{ bg: bg || { type: 'color', color: '#FFFFFF' }, layers: [] }] }; }

  // A new layer sized for a w×h design.
  function newLayer(type, w, h, extra) {
    var m = Math.min(w, h), L = { id: uid(), type: type, x: 0, y: 0, w: 0, h: 0, rot: 0, opacity: 1, lock: false, field: '' };
    if (type === 'text') {
      L.text = 'Your words here'; L.font = 'Montserrat'; L.size = Math.round(m * 0.075); L.weight = 800; L.color = '#111111';
      L.align = 'center'; L.lh = 1.15; L.italic = false; L.upper = false; L.bg = ''; L.pad = 0; L.radius = 0; L.shadow = false;
      L.w = Math.round(w * 0.8); L.h = Math.round(L.size * 1.3); L.x = Math.round((w - L.w) / 2); L.y = Math.round(h * 0.1);
    } else if (type === 'image') {
      L.src = ''; L.fit = 'cover'; L.radius = 0; L.flip = false; L.w = Math.round(w * 0.6); L.h = Math.round(h * 0.6); L.x = Math.round((w - L.w) / 2); L.y = Math.round((h - L.h) / 2);
    } else {
      L.fill = '#C9874A'; L.stroke = ''; L.sw = 0; L.radius = type === 'rect' ? Math.round(m * 0.03) : 0;
      L.w = Math.round(m * 0.4); L.h = Math.round(m * 0.4); L.x = Math.round((w - L.w) / 2); L.y = Math.round((h - L.h) / 2);
    }
    if (extra) for (var k in extra) L[k] = extra[k];
    return L;
  }

  // ---------- geometry ----------
  function center(L) { return { x: L.x + L.w / 2, y: L.y + L.h / 2 }; }
  // Point (px,py) in the layer's own unrotated frame.
  function toLocal(L, px, py) {
    var c = center(L), a = -(L.rot || 0) * Math.PI / 180, dx = px - c.x, dy = py - c.y;
    return { x: dx * Math.cos(a) - dy * Math.sin(a) + L.w / 2, y: dx * Math.sin(a) + dy * Math.cos(a) + L.h / 2 };
  }
  function hit(L, px, py, slack) {
    var p = toLocal(L, px, py), s = slack || 0;
    return p.x >= -s && p.y >= -s && p.x <= L.w + s && p.y <= L.h + s;
  }
  function topHit(layers, px, py, includeLocked) {
    for (var i = layers.length - 1; i >= 0; i--) { var L = layers[i]; if ((includeLocked || !L.lock) && !L.hidden && hit(L, px, py, 0)) return L; }
    return null;
  }
  // Snap a moving layer's centre to the design's centre lines.
  function snap(L, w, h, tol) {
    var c = center(L), g = { v: false, h: false };
    if (Math.abs(c.x - w / 2) <= tol) { L.x = Math.round(w / 2 - L.w / 2); g.v = true; }
    if (Math.abs(c.y - h / 2) <= tol) { L.y = Math.round(h / 2 - L.h / 2); g.h = true; }
    return g;
  }

  // ---------- "Resize for all": a design of w×h becomes tw×th. Full-bleed layers stretch to the new canvas; every
  // other layer keeps its place relative to the canvas and scales evenly, then stays inside the edges. ----------
  function isFullBleed(L, w, h) { return L.x <= w * 0.03 && L.y <= h * 0.03 && L.x + L.w >= w * 0.97 && L.y + L.h >= h * 0.97; }
  function resizeDoc(doc, w, h, tw, th) {
    var out = clone(doc), sx = tw / w, sy = th / h, s = Math.min(sx, sy);
    out.pages.forEach(function (pg) {
      pg.layers.forEach(function (L) {
        if (isFullBleed(L, w, h) && (L.rot || 0) === 0) { L.x = 0; L.y = 0; L.w = tw; L.h = th; L.id = uid(); return; }
        var c = center(L), nw = Math.max(4, Math.round(L.w * s)), nh = Math.max(4, Math.round(L.h * s));
        if (L.type === 'text') { L.size = Math.max(8, Math.round(L.size * s)); L.pad = Math.round((L.pad || 0) * s); nw = Math.min(nw, Math.round(tw * 0.96)); }
        if (L.radius) L.radius = Math.round(L.radius * s);
        if (L.sw) L.sw = Math.max(1, Math.round(L.sw * s));
        var nx = Math.round(c.x * sx - nw / 2), ny = Math.round(c.y * sy - nh / 2);
        L.x = Math.min(Math.max(nx, Math.min(0, tw - nw)), Math.max(0, tw - nw));
        L.y = Math.min(Math.max(ny, Math.min(0, th - nh)), Math.max(0, th - nh));
        L.w = nw; L.h = nh; L.id = uid();
      });
    });
    return out;
  }

  // "Use in any size" (26 Dec 2026): a ready-made template keeps its look in a very different shape. Close shapes use
  // resizeDoc. A much wider shape (a YouTube thumbnail, a Facebook cover, a web banner) gets two columns: the main
  // photo on one side, the words on the other, each kept in proportion. Background layers stretch; shapes that only
  // peek in from an edge stay at their edge.
  function bbox(list) {
    var b = { x: Infinity, y: Infinity, r: -Infinity, b: -Infinity };
    list.forEach(function (L) { b.x = Math.min(b.x, L.x); b.y = Math.min(b.y, L.y); b.r = Math.max(b.r, L.x + L.w); b.b = Math.max(b.b, L.y + L.h); });
    return { x: b.x, y: b.y, w: Math.max(1, b.r - b.x), h: Math.max(1, b.b - b.y) };
  }
  function scaleLayer(L, s) {
    if (L.type === 'text') { L.size = Math.max(8, Math.round(L.size * s)); L.pad = Math.round((L.pad || 0) * s); }
    if (L.radius) L.radius = Math.round(L.radius * s);
    if (L.sw) L.sw = Math.max(1, Math.round(L.sw * s));
  }
  // move a group so its box B fills as much of A as it can without changing its shape, centred in A
  function fitGroup(list, B, A) {
    var s = Math.min(A.w / B.w, A.h / B.h), ox = A.x + (A.w - B.w * s) / 2, oy = A.y + (A.h - B.h * s) / 2;
    list.forEach(function (L) {
      L.x = Math.round(ox + (L.x - B.x) * s); L.y = Math.round(oy + (L.y - B.y) * s);
      L.w = Math.max(4, Math.round(L.w * s)); L.h = Math.max(4, Math.round(L.h * s)); scaleLayer(L, s); L.id = uid();
    });
  }
  // rows of words that sat far apart on a tall design move closer, so the words can be bigger in a short column
  function closeGaps(list, gap) {
    var rows = [];
    list.slice().sort(function (a, b) { return a.y - b.y; }).forEach(function (L) {
      var row = rows[rows.length - 1];
      if (row && L.y < row.b) { row.items.push(L); row.b = Math.max(row.b, L.y + L.h); } else rows.push({ y: L.y, b: L.y + L.h, items: [L] });
    });
    var shift = 0;
    rows.forEach(function (row, i) {
      if (i) { var prev = rows[i - 1], g = row.y - prev.b; if (g > gap) shift += g - gap; }
      row.items.forEach(function (L) { L.y -= shift; });
    });
  }
  function crossesEdge(L, w, h) { return L.x < 0 || L.y < 0 || L.x + L.w > w || L.y + L.h > h; }
  function adaptDoc(doc, w, h, tw, th) {
    var r = (tw / th) / (w / h);
    if (r < 1.25 || (r < 1.5 && tw < th * 1.1)) return resizeDoc(doc, w, h, tw, th);
    var out = clone(doc), sx = tw / w, sy = th / h, m = Math.round(Math.min(tw, th) * 0.06);
    out.pages.forEach(function (pg) {
      var rest = [], edge = [];
      pg.layers.forEach(function (L) {
        if (isFullBleed(L, w, h) && (L.rot || 0) === 0) { L.x = 0; L.y = 0; L.w = tw; L.h = th; L.id = uid(); return; }
        if (L.type !== 'text' && L.type !== 'image' && !L.field && crossesEdge(L, w, h)) edge.push(L); else rest.push(L);
      });
      // edge shapes: keep their place against the edge, sized like resizeDoc does
      var s0 = Math.min(sx, sy);
      edge.forEach(function (L) {
        var c = center(L), nw = Math.round(L.w * s0), nh = Math.round(L.h * s0);
        L.x = Math.round(c.x * sx - nw / 2); L.y = Math.round(c.y * sy - nh / 2); L.w = nw; L.h = nh; scaleLayer(L, s0); L.id = uid();
      });
      if (!rest.length) return;
      var hero = null;
      rest.forEach(function (L) { if (L.type === 'image' && (L.rot || 0) === 0 && L.w * L.h >= w * h * 0.18 && (!hero || L.w * L.h > hero.w * hero.h)) hero = L; });
      if (!hero) { fitGroup(rest, bbox(rest), { x: m, y: m, w: tw - 2 * m, h: th - 2 * m }); return; }
      var H = { x: hero.x, y: hero.y, w: hero.w, h: hero.h }, inH = function (L) { var c = center(L); return c.x >= H.x && c.x <= H.x + H.w && c.y >= H.y && c.y <= H.y + H.h; };
      var withHero = rest.filter(function (L) { return L !== hero && inH(L); }), words = rest.filter(function (L) { return L !== hero && !inH(L); });
      var left = H.x + H.w / 2 < w * 0.45, flush = H.x <= w * 0.03 || H.x + H.w >= w * 0.97 || H.y <= h * 0.03 || H.y + H.h >= h * 0.97;
      var cw = Math.round(tw * (words.length ? 0.48 : 1)), T = flush ? { x: left ? 0 : tw - cw, y: 0, w: cw, h: th } : { x: left ? m : tw - cw + m / 2, y: m, w: cw - 1.5 * m, h: th - 2 * m };
      if (!words.length) T = flush ? { x: 0, y: 0, w: tw, h: th } : { x: m, y: m, w: tw - 2 * m, h: th - 2 * m };
      // the photo takes its column (cover fit crops it); things on the photo keep their place on it
      var hs = Math.min(T.w / H.w, T.h / H.h);
      withHero.forEach(function (L) {
        var c = center(L), nw = Math.max(4, Math.round(L.w * hs)), nh = Math.max(4, Math.round(L.h * hs));
        var nx = T.x + (c.x - H.x) / H.w * T.w - nw / 2, ny = T.y + (c.y - H.y) / H.h * T.h - nh / 2;
        L.x = Math.round(Math.min(Math.max(nx, T.x), T.x + T.w - nw)); L.y = Math.round(Math.min(Math.max(ny, T.y), T.y + T.h - nh));
        L.w = nw; L.h = nh; scaleLayer(L, hs); L.id = uid();
      });
      hero.x = Math.round(T.x); hero.y = Math.round(T.y); hero.w = Math.round(T.w); hero.h = Math.round(T.h); hero.fit = 'cover'; if (hero.radius) hero.radius = Math.round(hero.radius * hs); hero.id = uid();
      if (words.length) { closeGaps(words, h * 0.05); fitGroup(words, bbox(words), { x: left ? cw + m / 2 : m, y: m, w: tw - cw - 1.5 * m, h: th - 2 * m }); }
    });
    return out;
  }

  // ---------- the claims check: wording that a wellness or product post must not use ----------
  var CLAIMS = [
    [/\bcur(e|es|ed|ing)\b/i, 'says it cures something'],
    [/\btreat(s|ed|ing|ment|ments)?\b/i, 'says it treats a condition'],
    [/\bheal(s|ed|ing)?\b/i, 'says it heals'],
    [/\bprevent(s|ed|ing|ion)?\b/i, 'says it prevents something'],
    [/\bguarantee(s|d)?\b|\bguaranteed results?\b/i, 'promises a guaranteed result'],
    [/\b100\s?%\s?(safe|effective|natural|guaranteed|results?)\b/i, 'claims 100%'],
    [/\bmiracle\b/i, 'calls it a miracle'],
    [/\bno side[- ]effects?\b/i, 'claims no side effects'],
    [/\bclinically (proven|tested)\b|\bscientifically proven\b/i, 'claims it is proven'],
    [/\bdoctors? (recommended|approved)\b|\bFDA[- ]approved\b|\bFDA\b/i, 'claims a doctor or regulator approves it'],
    [/\bpermanent(ly)?\b/i, 'promises a permanent result'],
    [/\blose \d+\s?(kg|kilos?|pounds|lbs)\b/i, 'promises weight loss in numbers'],
    [/\b(diabetes|cancer|hypertension|high blood pressure|arthritis|infertility|covid|hiv|stroke|ulcer|asthma)\b/i, 'names a disease']
  ];
  function claims(text) {
    var found = [], t = String(text || '');
    CLAIMS.forEach(function (c) { var m = t.match(c[0]); if (m) found.push({ word: m[0], why: c[1] }); });
    return found;
  }
  function docText(doc) {
    var out = [doc.caption || ''];
    (doc.pages || []).forEach(function (p) { (p.layers || []).forEach(function (L) { if (L.type === 'text') out.push(L.text || ''); }); });
    return out.join('\n');
  }

  // ---------- drawing ----------
  function fontStr(L, scale) {
    return (L.italic ? 'italic ' : '') + (L.weight || 400) + ' ' + Math.max(1, L.size * scale) + 'px "' + (L.font || 'Manrope') + '", system-ui, sans-serif';
  }
  // Break text into lines that fit maxW (respecting the lines the person typed).
  function wrapLines(ctx, text, maxW) {
    var out = [];
    String(text == null ? '' : text).split('\n').forEach(function (para) {
      var words = para.split(/\s+/).filter(function (x) { return x.length; }), line = '';
      if (!words.length) { out.push(''); return; }
      words.forEach(function (wd) {
        var t = line ? line + ' ' + wd : wd;
        if (ctx.measureText(t).width <= maxW || !line) {
          // a single word wider than the box is broken by letters
          if (!line && ctx.measureText(wd).width > maxW) {
            var part = '';
            for (var i = 0; i < wd.length; i++) { if (ctx.measureText(part + wd[i]).width > maxW && part) { out.push(part); part = ''; } part += wd[i]; }
            line = part;
          } else line = t;
        } else { out.push(line); line = wd; }
      });
      out.push(line);
    });
    return out;
  }
  // The height a text layer needs at its width (also used to keep L.h right after editing).
  function textHeight(ctx, L) {
    ctx.font = fontStr(L, 1);
    var lines = wrapLines(ctx, L.upper ? String(L.text || '').toUpperCase() : L.text, Math.max(10, L.w - 2 * (L.pad || 0)));
    return Math.ceil(lines.length * L.size * (L.lh || 1.2) + 2 * (L.pad || 0));
  }
  function roundRect(ctx, x, y, w, h, r) {
    r = Math.max(0, Math.min(r || 0, w / 2, h / 2));
    ctx.beginPath(); ctx.moveTo(x + r, y); ctx.lineTo(x + w - r, y); ctx.arcTo(x + w, y, x + w, y + r, r); ctx.lineTo(x + w, y + h - r);
    ctx.arcTo(x + w, y + h, x + w - r, y + h, r); ctx.lineTo(x + r, y + h); ctx.arcTo(x, y + h, x, y + h - r, r); ctx.lineTo(x, y + r); ctx.arcTo(x, y, x + r, y, r); ctx.closePath();
  }
  function drawBg(ctx, bg, w, h) {
    bg = bg || { type: 'color', color: '#FFFFFF' };
    if (bg.type === 'gradient') {
      var a = (bg.angle == null ? 160 : bg.angle) * Math.PI / 180, cx = w / 2, cy = h / 2, r = Math.sqrt(w * w + h * h) / 2;
      var g = ctx.createLinearGradient(cx - Math.sin(a) * r, cy + Math.cos(a) * r, cx + Math.sin(a) * r, cy - Math.cos(a) * r);
      g.addColorStop(0, bg.color || '#FFFFFF'); g.addColorStop(1, bg.color2 || '#000000'); ctx.fillStyle = g;
    } else if (bg.type === 'none') { ctx.clearRect(0, 0, w, h); return; }
    else ctx.fillStyle = bg.color || '#FFFFFF';
    ctx.fillRect(0, 0, w, h);
  }
  // Draw one page. images: { path: drawable } for loaded pictures. scale: canvas pixels per design pixel.
  function drawPage(ctx, page, w, h, scale, images, opt) {
    opt = opt || {};
    ctx.save(); ctx.scale(scale, scale);
    drawBg(ctx, page.bg, w, h);
    (page.layers || []).forEach(function (L) {
      if (L.hidden) return;
      ctx.save();
      ctx.globalAlpha = L.opacity == null ? 1 : L.opacity;
      var c = center(L); ctx.translate(c.x, c.y); ctx.rotate((L.rot || 0) * Math.PI / 180); ctx.translate(-L.w / 2, -L.h / 2);
      if (L.type === 'rect' || L.type === 'ellipse') {
        if (L.type === 'rect') roundRect(ctx, 0, 0, L.w, L.h, L.radius); else { ctx.beginPath(); ctx.ellipse(L.w / 2, L.h / 2, L.w / 2, L.h / 2, 0, 0, Math.PI * 2); }
        if (L.fill) { ctx.fillStyle = L.fill; ctx.fill(); }
        if (L.stroke && L.sw) { ctx.lineWidth = L.sw; ctx.strokeStyle = L.stroke; ctx.stroke(); }
      } else if (L.type === 'image') {
        var img = images && L.src ? images[L.src] : null;
        if (L.radius) { roundRect(ctx, 0, 0, L.w, L.h, L.radius); ctx.clip(); }
        if (img && img.width) {
          var iw = img.width, ih = img.height, k = L.fit === 'contain' ? Math.min(L.w / iw, L.h / ih) : Math.max(L.w / iw, L.h / ih);
          var dw = iw * k, dh = ih * k;
          if (L.flip) { ctx.translate(L.w, 0); ctx.scale(-1, 1); }
          ctx.drawImage(img, (L.w - dw) / 2, (L.h - dh) / 2, dw, dh);
        } else if (opt.placeholders !== false) {
          ctx.fillStyle = 'rgba(128,128,128,.25)'; ctx.fillRect(0, 0, L.w, L.h);
          ctx.strokeStyle = 'rgba(128,128,128,.7)'; ctx.lineWidth = Math.max(2, Math.min(L.w, L.h) * 0.01); ctx.setLineDash([12, 8]); ctx.strokeRect(0, 0, L.w, L.h); ctx.setLineDash([]);
          ctx.fillStyle = 'rgba(90,90,90,.9)'; ctx.font = '600 ' + Math.max(12, Math.min(L.w, L.h) * 0.08) + 'px Manrope, sans-serif'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
          ctx.fillText(L.field ? L.field : 'Picture', L.w / 2, L.h / 2);
        }
      } else if (L.type === 'text') {
        ctx.font = fontStr(L, 1);
        var pad = L.pad || 0, txt = L.upper ? String(L.text || '').toUpperCase() : L.text, lines = wrapLines(ctx, txt, Math.max(10, L.w - 2 * pad));
        var lh = L.size * (L.lh || 1.2);
        if (L.bg) { ctx.fillStyle = L.bg; roundRect(ctx, 0, 0, L.w, L.h, L.radius || 0); ctx.fill(); }
        if (L.shadow) { ctx.shadowColor = 'rgba(0,0,0,.45)'; ctx.shadowBlur = L.size * 0.25; ctx.shadowOffsetY = L.size * 0.06; }
        ctx.fillStyle = L.color || '#111'; ctx.textBaseline = 'middle';
        ctx.textAlign = L.align === 'left' ? 'left' : L.align === 'right' ? 'right' : 'center';
        var tx = L.align === 'left' ? pad : L.align === 'right' ? L.w - pad : L.w / 2;
        lines.forEach(function (ln, i) { ctx.fillText(ln, tx, pad + lh * i + lh / 2); });
      }
      ctx.restore();
    });
    ctx.restore();
  }

  // ---------- PDF: one page per picture (JPEG), at the given dots per inch ----------
  function pdf(pages, dpi) {
    dpi = dpi || 72;
    var enc = function (s) { var b = new Uint8Array(s.length); for (var i = 0; i < s.length; i++) b[i] = s.charCodeAt(i) & 255; return b; };
    var parts = [], offs = [], pos = 0, objs = 0;
    function add(b) { parts.push(b); pos += b.length; }
    function obj(n, head, stream) {
      offs[n] = pos;
      if (stream) { add(enc(n + ' 0 obj\n' + head + '\nstream\n')); add(stream); add(enc('\nendstream\nendobj\n')); }
      else add(enc(n + ' 0 obj\n' + head + '\nendobj\n'));
    }
    add(enc('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n'));
    var n = pages.length, kids = [];
    for (var i = 0; i < n; i++) kids.push((3 + i * 3) + ' 0 R');
    obj(1, '<< /Type /Catalog /Pages 2 0 R >>');
    obj(2, '<< /Type /Pages /Kids [' + kids.join(' ') + '] /Count ' + n + ' >>');
    pages.forEach(function (p, i) {
      var pw = +(p.w * 72 / dpi).toFixed(2), ph = +(p.h * 72 / dpi).toFixed(2), po = 3 + i * 3;
      var content = enc('q ' + pw + ' 0 0 ' + ph + ' 0 0 cm /Im0 Do Q');
      obj(po, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ' + pw + ' ' + ph + '] /Resources << /XObject << /Im0 ' + (po + 2) + ' 0 R >> >> /Contents ' + (po + 1) + ' 0 R >>');
      obj(po + 1, '<< /Length ' + content.length + ' >>', content);
      obj(po + 2, '<< /Type /XObject /Subtype /Image /Width ' + p.w + ' /Height ' + p.h + ' /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ' + p.jpeg.length + ' >>', p.jpeg);
    });
    objs = 2 + n * 3;
    var xref = pos, x = 'xref\n0 ' + (objs + 1) + '\n0000000000 65535 f \n';
    for (var j = 1; j <= objs; j++) x += ('0000000000' + offs[j]).slice(-10) + ' 00000 n \n';
    x += 'trailer\n<< /Size ' + (objs + 1) + ' /Root 1 0 R >>\nstartxref\n' + xref + '\n%%EOF\n';
    add(enc(x));
    var out = new Uint8Array(pos), at = 0;
    parts.forEach(function (b) { out.set(b, at); at += b.length; });
    return out;
  }

  // ---------- product cut-out (U²-Net small model, 320×320) ----------
  var CUT = 320, MEAN = [0.485, 0.456, 0.406], STD = [0.229, 0.224, 0.225];
  // RGBA pixels of a 320×320 picture → the model's input (1×3×320×320, normalised like the model was trained).
  function cutInput(rgba) {
    var n = CUT * CUT, out = new Float32Array(3 * n), max = 1;
    for (var i = 0; i < n * 4; i++) if ((i & 3) !== 3 && rgba[i] > max) max = rgba[i];
    for (var p = 0; p < n; p++) for (var c = 0; c < 3; c++) out[c * n + p] = (rgba[p * 4 + c] / max - MEAN[c]) / STD[c];
    return out;
  }
  // The model's first output → a 320×320 mask from 0 to 255 (stretched so the faintest is 0 and the strongest 255).
  function cutMask(pred) {
    var n = CUT * CUT, lo = Infinity, hi = -Infinity, out = new Uint8ClampedArray(n);
    for (var i = 0; i < n; i++) { if (pred[i] < lo) lo = pred[i]; if (pred[i] > hi) hi = pred[i]; }
    var span = hi - lo || 1;
    for (var j = 0; j < n; j++) out[j] = Math.round((pred[j] - lo) / span * 255);
    return out;
  }
  // The smallest box around the parts of an alpha channel above the threshold: {x,y,w,h} or null.
  function alphaBox(alpha, w, h, threshold) {
    var t = threshold == null ? 16 : threshold, x0 = w, y0 = h, x1 = -1, y1 = -1;
    for (var y = 0; y < h; y++) for (var x = 0; x < w; x++) if (alpha[y * w + x] > t) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    return x1 < 0 ? null : { x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1 };
  }

  return {
    GROUPS: GROUPS, FORMATS: FORMATS, format: format, FONTS: FONTS, FONT_CSS: FONT_CSS, CATEGORIES: CATEGORIES,
    uid: uid, clone: clone, newDoc: newDoc, newLayer: newLayer, center: center, toLocal: toLocal, hit: hit, topHit: topHit, snap: snap,
    isFullBleed: isFullBleed, resizeDoc: resizeDoc, adaptDoc: adaptDoc, claims: claims, docText: docText,
    fontStr: fontStr, wrapLines: wrapLines, textHeight: textHeight, drawPage: drawPage, pdf: pdf,
    CUT: CUT, cutInput: cutInput, cutMask: cutMask, alphaBox: alphaBox
  };
});
