// Ready-made social post templates for Design Studio (App 47), 25 Dec 2026.
// Each template is a finished layout of layers (text, shapes and empty photo frames) in Design Studio's own format,
// at an Instagram or Facebook size. Its blanks (headline, price, photo, contact…) are marked, so a new design made from
// it opens on "Fill the blanks". Photo frames start empty: the person adds their own photo. No outside pictures.
// No screen code here: the same file runs in HQ and in the tests.
(function (root, make) {
  if (typeof module === 'object' && module.exports) module.exports = make(require('./design-core.js'));
  else root.LZPostTemplates = make(root.LZDesignCore);
})(typeof self !== 'undefined' ? self : this, function (C) {
  'use strict';

  function mk(w, h) {
    var L = [];
    var api = {
      t: function (x, y, ww, hh, text, o) { o = o || {}; L.push(C.newLayer('text', w, h, merge({ x: x, y: y, w: ww, h: hh, text: text, font: 'Montserrat', size: 60, weight: 800, color: '#111111', align: 'left', lh: 1.15 }, o))); return api; },
      r: function (x, y, ww, hh, fill, o) { L.push(C.newLayer('rect', w, h, merge({ x: x, y: y, w: ww, h: hh, fill: fill, radius: 0 }, o))); return api; },
      e: function (x, y, ww, hh, fill, o) { L.push(C.newLayer('ellipse', w, h, merge({ x: x, y: y, w: ww, h: hh, fill: fill }, o))); return api; },
      i: function (x, y, ww, hh, field, o) { L.push(C.newLayer('image', w, h, merge({ x: x, y: y, w: ww, h: hh, field: field || 'Photo', fit: 'cover' }, o))); return api; },
      layers: L
    };
    return api;
  }
  function merge(a, b) { if (b) for (var k in b) a[k] = b[k]; return a; }

  // [id, name, kind, format, background, draw(api, w, h)]
  var LIST = [
    ['sale-bold', 'Big sale', 'Sale', 'ig-square', { type: 'gradient', color: '#FF4D2E', color2: '#FFB200', angle: 160 }, function (a) {
      a.e(620, -120, 600, 600, 'rgba(255,255,255,0.14)').e(-160, 760, 460, 460, 'rgba(255,255,255,0.12)')
        .t(70, 70, 700, 80, 'Weekend only', { font: 'Poppins', size: 46, weight: 600, color: '#FFFFFF', field: 'Small line' })
        .t(64, 175, 900, 260, 'BIG SALE', { font: 'Anton', size: 230, weight: 400, color: '#FFFFFF', lh: 1.0, field: 'Headline' })
        .r(70, 470, 520, 120, '#111111', { radius: 60 })
        .t(70, 470, 520, 120, 'UP TO 50% OFF', { font: 'Montserrat', size: 52, weight: 900, color: '#FFD23F', align: 'center', pad: 34, field: 'Offer' })
        .i(560, 560, 440, 440, 'Product photo', { radius: 220 })
        .t(70, 660, 470, 140, 'On selected items while stock lasts', { font: 'Poppins', size: 38, weight: 500, color: '#FFFFFF', field: 'Details' })
        .t(70, 900, 470, 60, 'Call or WhatsApp: your number', { font: 'Poppins', size: 32, weight: 700, color: '#111111', field: 'Contact' });
    }],
    ['product-price', 'Product with price', 'Shop', 'ig-portrait', { type: 'color', color: '#F6F1EA' }, function (a) {
      a.i(0, 0, 1080, 860, 'Product photo')
        .r(60, 760, 360, 130, '#111111', { radius: 24 })
        .t(60, 760, 360, 130, 'GH₵ 250', { font: 'Montserrat', size: 62, weight: 900, color: '#FFFFFF', align: 'center', pad: 32, field: 'Price' })
        .t(60, 930, 960, 180, 'Product name goes here', { font: 'Playfair Display', size: 74, weight: 700, color: '#111111', field: 'Product name' })
        .t(60, 1110, 960, 100, 'One short line about why people love it.', { font: 'Inter', size: 38, weight: 400, color: '#5A534B', field: 'Details' })
        .r(60, 1230, 960, 2, '#D8CCBC')
        .t(60, 1250, 960, 60, 'Order on WhatsApp · your number', { font: 'Inter', size: 34, weight: 600, color: '#111111', field: 'Contact' });
    }],
    ['new-arrival', 'New arrival', 'Shop', 'ig-square', { type: 'color', color: '#111111' }, function (a) {
      a.i(430, 0, 650, 1080, 'Product photo')
        .r(0, 0, 470, 1080, '#111111')
        .t(60, 110, 380, 60, 'JUST IN', { font: 'Inter', size: 34, weight: 800, color: '#E8A12B', upper: true, field: 'Small line' })
        .t(60, 180, 400, 420, 'New arrival', { font: 'Bebas Neue', size: 170, weight: 400, color: '#FFFFFF', lh: 0.95, field: 'Headline' })
        .t(60, 600, 360, 200, 'Sizes S to XL. Limited pieces.', { font: 'Inter', size: 38, weight: 400, color: '#D9D4CC', field: 'Details' })
        .r(60, 860, 320, 96, '#E8A12B', { radius: 48 })
        .t(60, 860, 320, 96, 'Shop now', { font: 'Inter', size: 38, weight: 800, color: '#111111', align: 'center', pad: 26, field: 'Button' });
    }],
    ['food-special', 'Today\'s special', 'Food', 'ig-square', { type: 'color', color: '#B5341D' }, function (a) {
      a.e(500, 160, 640, 640, '#F2A531').i(540, 200, 560, 560, 'Food photo', { radius: 280 })
        .t(60, 90, 600, 70, 'TODAY\'S SPECIAL', { font: 'Montserrat', size: 40, weight: 800, color: '#F2A531', field: 'Small line' })
        .t(60, 170, 520, 330, 'Jollof and grilled chicken', { font: 'Playfair Display', size: 92, weight: 800, color: '#FFFFFF', lh: 1.05, field: 'Dish' })
        .t(60, 520, 460, 120, 'With fresh salad and our hot shito', { font: 'Inter', size: 36, weight: 400, color: '#FBE3D9', field: 'Details' })
        .r(60, 700, 330, 120, '#FFFFFF', { radius: 60 })
        .t(60, 700, 330, 120, 'GH₵ 60', { font: 'Montserrat', size: 58, weight: 900, color: '#B5341D', align: 'center', pad: 30, field: 'Price' })
        .t(60, 920, 960, 70, 'Order on WhatsApp · your number', { font: 'Inter', size: 36, weight: 700, color: '#FFFFFF', field: 'Contact' });
    }],
    ['food-delivery', 'We deliver (story)', 'Food', 'ig-story', { type: 'gradient', color: '#2E1A12', color2: '#7A2E14', angle: 180 }, function (a) {
      a.i(90, 380, 900, 900, 'Food photo', { radius: 60 })
        .t(90, 140, 900, 80, 'HUNGRY?', { font: 'Anton', size: 80, weight: 400, color: '#F2A531', align: 'center', field: 'Small line' })
        .t(90, 220, 900, 140, 'We deliver', { font: 'Playfair Display', size: 120, weight: 800, color: '#FFFFFF', align: 'center', field: 'Headline' })
        .t(90, 1330, 900, 160, 'Hot meals to your door, every day from 10am', { font: 'Inter', size: 48, weight: 500, color: '#F7E6DA', align: 'center', field: 'Details' })
        .r(190, 1560, 700, 130, '#F2A531', { radius: 65 })
        .t(190, 1560, 700, 130, 'Order now: your number', { font: 'Inter', size: 44, weight: 800, color: '#2E1A12', align: 'center', pad: 38, field: 'Contact' });
    }],
    ['beauty-promo', 'Beauty offer', 'Beauty', 'ig-portrait', { type: 'color', color: '#F7EDE8' }, function (a) {
      a.i(80, 80, 920, 760, 'Photo', { radius: 40 })
        .r(140, 780, 800, 420, '#FFFFFF', { radius: 36 })
        .t(180, 820, 720, 60, 'GLOW BEAUTY LOUNGE', { font: 'Inter', size: 30, weight: 700, color: '#B9707A', align: 'center', field: 'Business name' })
        .t(180, 880, 720, 180, 'Pamper yourself this weekend', { font: 'Playfair Display', size: 70, weight: 700, italic: true, color: '#2A1E1E', align: 'center', field: 'Headline' })
        .t(180, 1060, 720, 60, '20% off facials and massages', { font: 'Inter', size: 38, weight: 600, color: '#B9707A', align: 'center', field: 'Offer' })
        .t(180, 1130, 720, 50, 'Book: your number', { font: 'Inter', size: 32, weight: 500, color: '#5A4B4B', align: 'center', field: 'Contact' });
    }],
    ['church-service', 'Church service', 'Church', 'ig-square', { type: 'gradient', color: '#0F1A38', color2: '#1E2F55', angle: 180 }, function (a) {
      a.e(240, -380, 600, 600, 'rgba(201,162,75,0.18)')
        .t(80, 100, 920, 60, 'JOIN US THIS SUNDAY', { font: 'Lato', size: 36, weight: 700, color: '#C9A24B', align: 'center', field: 'Small line' })
        .t(80, 180, 920, 260, 'Walking in faith', { font: 'Playfair Display', size: 120, weight: 700, color: '#FFFFFF', align: 'center', lh: 1.05, field: 'Theme' })
        .r(390, 470, 300, 4, '#C9A24B')
        .t(80, 510, 920, 70, 'Speaker: name of the minister', { font: 'Lato', size: 40, weight: 400, color: '#E6E2D8', align: 'center', field: 'Speaker' })
        .r(130, 640, 820, 220, 'rgba(255,255,255,0.08)', { radius: 28 })
        .t(160, 670, 760, 70, 'Sunday · 9:00 am', { font: 'Montserrat', size: 52, weight: 800, color: '#FFFFFF', align: 'center', field: 'Day and time' })
        .t(160, 760, 760, 70, 'Church name, area', { font: 'Lato', size: 38, weight: 400, color: '#C9A24B', align: 'center', field: 'Place' })
        .t(80, 940, 920, 60, 'Everyone is welcome', { font: 'Lato', size: 34, weight: 700, color: '#E6E2D8', align: 'center', field: 'Bottom line' });
    }],
    ['event-flyer', 'Event flyer', 'Event', 'ig-portrait', { type: 'color', color: '#1D1B4B' }, function (a) {
      a.i(0, 0, 1080, 640, 'Event photo')
        .r(0, 560, 1080, 790, '#1D1B4B')
        .r(70, 520, 330, 90, '#FF7A59', { radius: 45 })
        .t(70, 520, 330, 90, 'SAT 28 DEC', { font: 'Montserrat', size: 38, weight: 900, color: '#FFFFFF', align: 'center', pad: 24, field: 'Date' })
        .t(70, 650, 940, 300, 'Year-end business mixer', { font: 'Montserrat', size: 100, weight: 700, color: '#FFFFFF', lh: 1.02, field: 'Event name' })
        .t(70, 960, 940, 120, 'Meet other business owners, share ideas and grow your network.', { font: 'Inter', size: 36, weight: 400, color: '#C9C6EE', field: 'Details' })
        .t(70, 1120, 940, 60, '4:00 pm · Venue name, area', { font: 'Inter', size: 38, weight: 700, color: '#FFFFFF', field: 'Time and place' })
        .t(70, 1200, 940, 60, 'Free entry · Register: your number', { font: 'Inter', size: 34, weight: 600, color: '#FF7A59', field: 'Contact' });
    }],
    ['hiring', 'We are hiring', 'Hiring', 'ig-square', { type: 'color', color: '#FFFFFF' }, function (a) {
      a.r(0, 0, 1080, 1080, '#F5B722').r(50, 50, 980, 980, '#FFFFFF', { radius: 30 })
        .t(110, 120, 860, 60, 'JOIN OUR TEAM', { font: 'Inter', size: 34, weight: 800, color: '#1D5FBF', field: 'Small line' })
        .t(110, 190, 860, 260, 'We\'re hiring', { font: 'Anton', size: 170, weight: 400, color: '#111111', lh: 1.0, field: 'Headline' })
        .r(110, 420, 600, 100, '#1D5FBF', { radius: 18 })
        .t(110, 420, 600, 100, 'Sales assistant', { font: 'Montserrat', size: 48, weight: 800, color: '#FFFFFF', pad: 24, field: 'Role' })
        .t(110, 570, 860, 260, '• Friendly and good with people\n• Can work weekends\n• Lives near the shop', { font: 'Inter', size: 42, weight: 500, color: '#333333', lh: 1.45, field: 'What you need' })
        .t(110, 880, 860, 100, 'Send your CV on WhatsApp: your number', { font: 'Inter', size: 36, weight: 700, color: '#111111', field: 'How to apply' });
    }],
    ['opening-hours', 'Opening hours', 'Business info', 'ig-square', { type: 'color', color: '#0E7C86' }, function (a) {
      a.e(700, -200, 600, 600, 'rgba(255,255,255,0.10)')
        .t(80, 90, 920, 160, 'Opening hours', { font: 'Playfair Display', size: 110, weight: 700, color: '#FFFFFF', field: 'Headline' })
        .r(80, 300, 920, 560, '#FFFFFF', { radius: 32 })
        .t(140, 350, 800, 460, 'Monday to Friday\n8:00 am – 8:00 pm\n\nSaturday\n9:00 am – 6:00 pm\n\nSunday\nClosed', { font: 'Inter', size: 44, weight: 600, color: '#0B3B40', lh: 1.25, align: 'center', field: 'Hours' })
        .t(80, 910, 920, 70, 'Business name · area', { font: 'Inter', size: 38, weight: 600, color: '#DFF4F1', align: 'center', field: 'Business name' });
    }],
    ['tip', 'Tip of the day', 'Tips', 'ig-square', { type: 'color', color: '#F4EFE7' }, function (a) {
      a.t(80, 70, 300, 260, '“', { font: 'Playfair Display', size: 360, weight: 700, color: '#E2A97F', lh: 1 })
        .t(80, 100, 920, 60, 'TIP OF THE DAY', { font: 'Inter', size: 34, weight: 800, color: '#A8673A', align: 'right', field: 'Small line' })
        .t(80, 320, 920, 440, 'Drink water before you feel thirsty. Your body works better when it is never running low.', { font: 'Playfair Display', size: 66, weight: 600, color: '#1B1714', lh: 1.25, field: 'Tip' })
        .r(80, 840, 140, 6, '#E2A97F')
        .t(80, 880, 920, 60, 'Your business name', { font: 'Inter', size: 36, weight: 700, color: '#1B1714', field: 'Business name' });
    }],
    ['property', 'Property for rent or sale', 'Property', 'ig-square', { type: 'color', color: '#1F4D3A' }, function (a) {
      a.i(0, 0, 1080, 640, 'Property photo')
        .r(60, 580, 300, 90, '#C8A45C', { radius: 12 })
        .t(60, 580, 300, 90, 'FOR RENT', { font: 'Montserrat', size: 40, weight: 900, color: '#1F2A20', align: 'center', pad: 24, field: 'For rent or sale' })
        .t(60, 700, 960, 90, '3-bedroom house, East Legon', { font: 'Montserrat', size: 60, weight: 800, color: '#FFFFFF', field: 'Property' })
        .t(60, 800, 960, 60, '3 beds · 3 baths · parking · garden', { font: 'Inter', size: 38, weight: 400, color: '#CFE3D6', field: 'Details' })
        .t(60, 890, 600, 90, 'GH₵ 6,500 / month', { font: 'Montserrat', size: 58, weight: 900, color: '#C8A45C', field: 'Price' })
        .t(60, 990, 960, 50, 'Book a viewing: your number', { font: 'Inter', size: 34, weight: 600, color: '#FFFFFF', field: 'Contact' });
    }],
    ['admissions', 'Admissions open', 'School', 'ig-portrait', { type: 'color', color: '#1D5FBF' }, function (a) {
      a.e(-200, 1150, 360, 360, '#F5B722').e(820, -160, 420, 420, 'rgba(255,255,255,0.12)')
        .i(80, 380, 920, 560, 'School photo', { radius: 40 })
        .t(80, 110, 920, 70, 'BRIGHT FUTURE ACADEMY', { font: 'Poppins', size: 38, weight: 900, color: '#FFFFFF', align: 'right', field: 'School name' })
        .t(80, 180, 920, 180, 'Admissions open', { font: 'Poppins', size: 110, weight: 900, color: '#FFFFFF', align: 'right', field: 'Headline' })
        .t(80, 980, 920, 120, 'Creche · Nursery · KG · Primary · JHS', { font: 'Poppins', size: 46, weight: 800, color: '#FFE08A', align: 'center', field: 'Classes' })
        .r(190, 1130, 700, 120, '#F5B722', { radius: 60 })
        .t(190, 1130, 700, 120, 'Call: your number', { font: 'Poppins', size: 46, weight: 900, color: '#13366E', align: 'center', pad: 32, field: 'Contact' });
    }],
    ['grand-opening', 'Grand opening (story)', 'Event', 'ig-story', { type: 'gradient', color: '#111111', color2: '#3A2A10', angle: 180 }, function (a) {
      a.t(90, 260, 900, 80, 'YOU ARE INVITED', { font: 'Inter', size: 46, weight: 800, color: '#E8A12B', align: 'center', field: 'Small line' })
        .t(90, 360, 900, 420, 'Grand opening', { font: 'Playfair Display', size: 170, weight: 800, color: '#FFFFFF', align: 'center', lh: 1.0, field: 'Headline' })
        .i(190, 800, 700, 520, 'Photo', { radius: 40 })
        .t(90, 1370, 900, 90, 'Saturday 4 January · 10 am', { font: 'Inter', size: 54, weight: 700, color: '#FFFFFF', align: 'center', field: 'Day and time' })
        .t(90, 1470, 900, 70, 'Shop name, area', { font: 'Inter', size: 44, weight: 500, color: '#E8D9BF', align: 'center', field: 'Place' })
        .r(240, 1620, 600, 120, '#E8A12B', { radius: 60 })
        .t(240, 1620, 600, 120, 'Free gifts for the first 50', { font: 'Inter', size: 40, weight: 800, color: '#111111', align: 'center', pad: 38, field: 'Offer' });
    }],
    ['greeting', 'Season\'s greetings', 'Greeting', 'ig-square', { type: 'gradient', color: '#0F3D2E', color2: '#1E6B4F', angle: 160 }, function (a) {
      a.e(-120, -120, 380, 380, 'rgba(255,255,255,0.08)').e(830, 820, 380, 380, 'rgba(255,255,255,0.08)')
        .e(500, 170, 80, 80, '#E9C46A').e(470, 250, 140, 18, 'rgba(233,196,106,0.5)')
        .t(80, 330, 920, 300, 'Merry Christmas', { font: 'Dancing Script', size: 150, weight: 700, color: '#FFFFFF', align: 'center', lh: 1.0, field: 'Greeting' })
        .t(80, 640, 920, 160, 'and a happy new year from all of us', { font: 'Lato', size: 48, weight: 400, color: '#E9F2EC', align: 'center', field: 'Message' })
        .r(440, 840, 200, 4, '#E9C46A')
        .t(80, 880, 920, 70, 'Your business name', { font: 'Lato', size: 40, weight: 700, color: '#E9C46A', align: 'center', field: 'Business name' });
    }],
    ['fitness-class', 'Fitness class', 'Fitness', 'ig-portrait', { type: 'color', color: '#0D0D0F' }, function (a) {
      a.i(0, 0, 1080, 760, 'Gym photo')
        .r(0, 700, 1080, 650, '#0D0D0F')
        .t(70, 640, 600, 110, 'NEW CLASS', { font: 'Anton', size: 90, weight: 400, color: '#E63946', field: 'Small line' })
        .t(70, 760, 940, 260, 'Morning bootcamp', { font: 'Anton', size: 150, weight: 400, color: '#FFFFFF', lh: 0.98, upper: true, field: 'Class name' })
        .t(70, 1060, 940, 70, 'Mon · Wed · Fri — 6:00 am', { font: 'Inter', size: 44, weight: 700, color: '#FFB703', field: 'Days and time' })
        .t(70, 1150, 940, 70, 'First class free · your number', { font: 'Inter', size: 38, weight: 600, color: '#DADAE0', field: 'Contact' });
    }]
  ];

  var TEMPLATES = LIST.map(function (x) {
    var f = C.format(x[3]);
    return { id: x[0], name: x[1], kind: x[2], format_id: f.id, w: f.w, h: f.h, cat: f.cat, sizeName: f.groupName + ' · ' + f.name, bg: x[4], draw: x[5] };
  });
  function get(id) { for (var i = 0; i < TEMPLATES.length; i++) if (TEMPLATES[i].id === id) return TEMPLATES[i]; return null; }
  // a fresh Design Studio document for a template
  function doc(id) {
    var t = get(id); if (!t) return null;
    var a = mk(t.w, t.h); t.draw(a, t.w, t.h);
    var d = C.newDoc(t.w, t.h, JSON.parse(JSON.stringify(t.bg)));
    d.pages[0].layers = a.layers; d.ready = t.id;
    d.caption = '';
    return d;
  }
  function fonts(d) {
    var f = {}; d.pages.forEach(function (p) { p.layers.forEach(function (L) { if (L.type === 'text') f[L.font] = 1; }); });
    return Object.keys(f);
  }
  var KINDS = TEMPLATES.map(function (t) { return t.kind; }).filter(function (k, i, a) { return a.indexOf(k) === i; });
  return { TEMPLATES: TEMPLATES, KINDS: KINDS, get: get, doc: doc, fonts: fonts };
});
