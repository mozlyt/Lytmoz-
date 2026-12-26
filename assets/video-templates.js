// Ready-made video templates for the Creative House video editor (App 47 Creative Hub), 26 Dec 2026.
// Each template is a finished video plan in the editor's own format: title cards with the words already written, empty
// photo places ("Add: Product photo") where the person's own photos or videos go, and words on top of those places.
// No outside pictures, music or video: the person adds their own. No screen code except the small preview drawer.
(function (root, make) {
  if (typeof module === 'object' && module.exports) module.exports = make(require('./creative-video-core.js'));
  else root.LZVideoTemplates = make(root.LZVideoCore);
})(typeof self !== 'undefined' ? self : this, function (VC) {
  'use strict';
  var INK = '#1B1714', CU = '#D9956A', CREAM = '#F4EFE7';

  // T(text, sub, bg, look, len) is a title card; P(slot, words, len, motion) is a photo place with words on it.
  function T(text, sub, bg, look, len) { return { type: 'title', text: text, sub: sub || '', bg: bg || INK, look: look || 'plain', len: len || 2.5, fade: true }; }
  function P(slot, words, len, motion, pos, style) { return { type: 'photo', slot: slot, len: len || 3, motion: motion || 'zoomin', fade: true, say: words ? { text: words, pos: pos || 'bottom', style: style || 'box', size: 7 } : null }; }

  // [id, name, kind, format, caption style, [clips]]
  var LIST = [
    ['product-reel', 'Product reel', 'Shop', '9:16', 'box', [T('NEW IN', 'Just arrived this week', INK, 'big', 2), P('Product photo 1', 'Product name', 3, 'zoomin'), P('Product photo 2', 'GH₵ 250', 3, 'left', 'bottom', 'neon'), P('Product in use', 'Made for everyday use', 3, 'zoomout'), T('Order on WhatsApp', 'Your number · delivery in Accra', CU, 'plain', 3)]],
    ['flash-sale', 'Flash sale', 'Sale', '9:16', 'yellow', [T('FLASH SALE', 'Today only', '#C0392B', 'big', 2), T('UP TO 50% OFF', 'On selected items', INK, 'frame', 2.5), P('Sale item 1', 'Was GH₵ 200 · now GH₵ 100', 3, 'zoomin'), P('Sale item 2', 'Was GH₵ 150 · now GH₵ 90', 3, 'right'), T('Ends tonight', 'Call or WhatsApp: your number', '#C0392B', 'plain', 3)]],
    ['before-after', 'Before and after', 'Services', '9:16', 'box', [T('The difference', 'One visit', INK, 'bar', 2), P('Before photo', 'BEFORE', 3, 'none', 'top', 'bold'), P('After photo', 'AFTER', 3.5, 'zoomin', 'top', 'neon'), T('Book yours', 'Your business · your number', CU, 'plain', 3)]],
    ['food-menu', "Today's menu", 'Food', '9:16', 'box', [T("TODAY'S MENU", 'Fresh from our kitchen', '#7A2E12', 'big', 2.5), P('Dish 1', 'Jollof and chicken · GH₵ 60', 3, 'zoomin'), P('Dish 2', 'Banku and tilapia · GH₵ 80', 3, 'left'), P('Dish 3', 'Waakye special · GH₵ 45', 3, 'zoomout'), T('We deliver', 'Order on WhatsApp: your number', '#7A2E12', 'plain', 3)]],
    ['property-tour', 'Property tour', 'Real estate', '9:16', 'box', [T('FOR RENT', '3-bedroom house · East Legon', '#1f3b57', 'frame', 2.5), P('Outside of the house', 'Gated, with parking', 3, 'zoomin'), P('Living room', 'Bright living room', 3, 'left'), P('Kitchen', 'Fitted kitchen', 3, 'right'), P('Bedroom', 'Three bedrooms, all en suite', 3, 'zoomout'), T('Book a viewing', 'Agent name · your number', '#1f3b57', 'plain', 3)]],
    ['property-wide', 'Property listing (YouTube)', 'Real estate', '16:9', 'clean', [T('House for sale', 'Location · price', INK, 'bar', 3), P('Front of the house', 'Front view', 4, 'left', 'bottom', 'box'), P('Living area', 'Open living area', 4, 'zoomin'), P('Bedroom', 'Main bedroom', 4, 'right'), P('Garden or view', 'Garden', 4, 'zoomout'), T('Book a viewing', 'Your name · your number', CU, 'plain', 4)]],
    ['event-invite', 'Event invitation', 'Events', '9:16', 'clean', [T('YOU ARE INVITED', '', '#2a1f4e', 'big', 2), T('Year-end business mixer', 'Meet, share ideas, grow', '#2a1f4e', 'frame', 3), P('Venue or past event photo', 'Saturday 28 December · 4 pm', 3.5, 'zoomin'), T('Free entry', 'Register: your number', CU, 'plain', 3)]],
    ['testimonial', 'Client review', 'Services', '9:16', 'box', [T('What our clients say', '', CREAM, 'bar', 2), P('Client photo', '"Best service I have had in Accra."', 4, 'zoomin', 'middle', 'soft'), T('Client name', 'Customer since 2024', INK, 'plain', 2), T('Your business', 'Book: your number', CU, 'plain', 2.5)]],
    ['three-tips', 'Three tips', 'Tips', '9:16', 'clean', [T('3 tips for your skin', 'Save this for later', INK, 'bar', 2.5), T('Tip 1', 'Drink water through the day', '#1f6b42', 'big', 2.5), P('Photo for tip 1', '', 2.5, 'zoomin'), T('Tip 2', 'Sleep before 11 pm', '#25508f', 'big', 2.5), P('Photo for tip 2', '', 2.5, 'left'), T('Tip 3', 'Wear sunscreen every day', '#7a4f8f', 'big', 2.5), P('Photo for tip 3', '', 2.5, 'zoomout'), T('Follow for more', 'Your page name', INK, 'plain', 2.5)]],
    ['grand-opening', 'Grand opening', 'Events', '9:16', 'box', [T('GRAND OPENING', 'You are invited', '#2c2a1a', 'big', 2.5), P('Shop front', 'Shop name, area', 3, 'zoomin'), P('Inside the shop', 'Free gifts for the first 50', 3, 'right'), T('Saturday 4 January', '10 am · Shop name, area', CU, 'frame', 3)]],
    ['hiring', "We're hiring", 'Hiring', '9:16', 'clean', [T("WE'RE HIRING", 'Join our team', '#25508f', 'big', 2), T('Sales assistant', 'Full time · Accra', '#25508f', 'frame', 2.5), P('Team or workplace photo', 'Friendly team, room to grow', 3, 'zoomin'), T('Apply today', 'Send your CV to your email', CU, 'plain', 3)]],
    ['church-service', 'Church service', 'Church', '9:16', 'clean', [T('Join us this Sunday', '', '#1a2a4a', 'bar', 2.5), T('Walking in faith', 'Speaker: name of the minister', '#1a2a4a', 'frame', 3), P('Church or choir photo', 'Sunday · 9:00 am', 3.5, 'zoomin'), T('Everyone is welcome', 'Church name, area', CU, 'plain', 3)]],
    ['school-admissions', 'School admissions', 'School', '9:16', 'box', [T('ADMISSIONS OPEN', 'Bright Future Academy', '#1e5bbf', 'big', 2.5), P('Classroom photo', 'Creche · Nursery · KG · Primary · JHS', 3.5, 'zoomin'), P('Pupils at play', 'Small classes, caring teachers', 3, 'left'), T('Visit us', 'Call: your number', '#F2B705', 'plain', 3)]],
    ['fitness-class', 'Fitness class', 'Fitness', '9:16', 'pop', [T('MORNING WORKOUT', 'Every Saturday', INK, 'big', 2), P('Workout video or photo', 'All levels welcome', 4, 'zoomin', 'bottom', 'neon'), T('6:30 am', 'Gym name, area', '#C0392B', 'frame', 2.5), T('First class free', 'WhatsApp: your number', CU, 'plain', 2.5)]],
    ['holiday-greeting', 'Holiday greeting', 'Greetings', '1:1', 'clean', [T('Merry Christmas', 'and a happy new year', '#7a1f1f', 'big', 3), P('Team or family photo', 'From all of us', 3.5, 'zoomin', 'bottom', 'soft'), T('Thank you for a wonderful year', 'Your business name', '#1f4d2e', 'plain', 3)]],
    ['photo-story', 'Photo story', 'Any', '1:1', 'clean', [T('Our week', 'In pictures', CREAM, 'bar', 2), P('Photo 1', '', 2.5, 'zoomin'), P('Photo 2', '', 2.5, 'left'), P('Photo 3', '', 2.5, 'zoomout'), P('Photo 4', '', 2.5, 'right'), P('Photo 5', '', 2.5, 'zoomin'), T('See you next week', 'Your page name', CREAM, 'plain', 2.5)]],
    ['youtube-intro', 'YouTube intro', 'YouTube', '16:9', 'clean', [T('Channel name', 'New video every Friday', INK, 'big', 2.5), P('Clip or photo of you', "In today's video", 3, 'zoomin', 'bottom', 'box'), T('Subscribe', 'and turn on notifications', '#C0392B', 'frame', 2.5)]],
    ['day-in-life', 'A day at work', 'Any', '9:16', 'pop', [T('A day at work', 'Behind the scenes', INK, 'bar', 2), P('Morning', '7 am · opening up', 3, 'zoomin', 'top', 'box'), P('Midday', '12 pm · busy hour', 3, 'left', 'top', 'box'), P('Evening', '6 pm · last customer', 3, 'zoomout', 'top', 'box'), T('Come and see us', 'Your business, area', CU, 'plain', 2.5)]]
  ];
  var KINDS = [];
  LIST.forEach(function (x) { if (KINDS.indexOf(x[2]) < 0) KINDS.push(x[2]); });
  var TEMPLATES = LIST.map(function (x) {
    var secs = x[5].reduce(function (a, c) { return a + c.len; }, 0), slots = x[5].filter(function (c) { return c.slot; }).length;
    return { id: x[0], name: x[1], kind: x[2], format: x[3], seconds: Math.round(secs), slots: slots };
  });
  function get(id) { for (var i = 0; i < TEMPLATES.length; i++) if (TEMPLATES[i].id === id) return TEMPLATES[i]; return null; }
  function row(id) { for (var i = 0; i < LIST.length; i++) if (LIST[i][0] === id) return LIST[i]; return null; }
  // A fresh video project (the editor's data) made from a template.
  function data(id) {
    var x = row(id); if (!x) return null;
    var clips = [], texts = [], t = 0;
    x[5].forEach(function (c) {
      var k = JSON.parse(JSON.stringify(c)), say = k.say; delete k.say;
      clips.push(VC.normClip(k));
      if (say && say.text) texts.push(VC.normText({ text: say.text, start: t + 0.3, end: t + c.len - 0.1, pos: say.pos, style: say.style, size: say.size }));
      t += c.len;
    });
    return VC.normVideo({ format: x[3], back: 'blur', clips: clips, texts: texts, tracks: [], cues: [], capStyle: x[4], captions: true, duck: true, caption: '', template: id });
  }
  // Draws one still from a template (the first moment of a clip) on a small canvas, for the template list.
  function drawStill(ctx, id, index, W, Hh) {
    var d = data(id); if (!d) return;
    var c = d.clips[Math.min(index || 0, d.clips.length - 1)], tl = VC.timeline(d.clips)[Math.min(index || 0, d.clips.length - 1)];
    ctx.save();
    if (c.type === 'title') titleStill(ctx, c, W, Hh);
    else { ctx.fillStyle = '#3a312b'; ctx.fillRect(0, 0, W, Hh); ctx.strokeStyle = 'rgba(255,255,255,.5)'; ctx.setLineDash([W * 0.03, W * 0.02]); ctx.lineWidth = Math.max(1, W * 0.008); ctx.strokeRect(W * 0.08, Hh * 0.08, W * 0.84, Hh * 0.84); ctx.setLineDash([]);
      ctx.fillStyle = 'rgba(255,255,255,.75)'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.font = '600 ' + Math.round(W * 0.06) + 'px Inter, sans-serif'; ctx.fillText('+ ' + (c.slot || 'Photo'), W / 2, Hh / 2); }
    var w = VC.textsAt(d.texts, tl.start + 0.5)[0];
    if (w) { var sz = Math.round(W * 0.055); ctx.font = '800 ' + sz + 'px Inter, sans-serif'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      var y = w.pos === 'top' ? Hh * 0.16 : w.pos === 'middle' ? Hh / 2 : Hh * 0.82, tw = Math.min(W * 0.9, ctx.measureText(w.text).width + sz);
      ctx.fillStyle = 'rgba(0,0,0,.6)'; ctx.fillRect((W - tw) / 2, y - sz * 0.8, tw, sz * 1.6); ctx.fillStyle = w.style === 'neon' ? CU : '#fff'; ctx.fillText(w.text, W / 2, y, W * 0.86); }
    ctx.restore();
  }
  function lum(hex) { var m = /^#?([0-9a-f]{6})$/i.exec(hex || ''); if (!m) return 0; var n = parseInt(m[1], 16); return (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255; }
  function titleStill(ctx, c, W, Hh) {
    var dark = lum(c.bg) < 0.5; ctx.fillStyle = c.bg; ctx.fillRect(0, 0, W, Hh);
    ctx.fillStyle = dark ? '#fff' : INK; ctx.textBaseline = 'middle';
    var big = Math.round(W * (c.look === 'big' ? 0.15 : 0.11));
    ctx.font = '800 ' + big + 'px Inter, sans-serif';
    var left = c.look === 'bar', x0 = left ? W * 0.14 : W / 2; ctx.textAlign = left ? 'left' : 'center';
    var lines = VC.wrapLines(c.look === 'big' ? c.text.toUpperCase() : c.text, W * (left ? 0.74 : 0.84), function (s) { return ctx.measureText(s).width; });
    var y = Hh / 2 - (lines.length - 1) * big * 0.6 - (c.sub ? big * 0.4 : 0);
    lines.forEach(function (l, i) { ctx.fillText(l, x0, y + i * big * 1.15); });
    if (left) { ctx.fillStyle = CU; ctx.fillRect(W * 0.07, y - big * 0.6, W * 0.025, lines.length * big * 1.15 + (c.sub ? big : 0)); }
    if (c.look === 'frame') { ctx.strokeStyle = dark ? CU : INK; ctx.lineWidth = Math.max(2, W * 0.012); ctx.strokeRect(W * 0.06, Hh * 0.06, W * 0.88, Hh * 0.88); }
    if (c.sub) { var sm = Math.round(W * 0.065); ctx.font = '600 ' + sm + 'px Inter, sans-serif'; ctx.fillStyle = dark ? CU : '#9C5A2C'; ctx.fillText(c.sub, x0, y + lines.length * big * 1.15, W * 0.84); }
  }
  return { TEMPLATES: TEMPLATES, KINDS: KINDS, get: get, data: data, drawStill: drawStill };
});
