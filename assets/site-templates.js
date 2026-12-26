// Ready-made website templates for Website Builder (App 22), 25 Dec 2026.
// Each template turns plain data (words, colours, pictures, which sections show) into one complete web page that
// passes Website Builder's checks: one file, phone-ready, no outside scripts, forms that send nowhere until the site
// is published (then assets/site-forms.js sends them to HQ). Facts the business must give stay as [confirm: …] so the
// "Facts confirmed" check blocks publishing until they are filled in. The pictures are drawn art the person swaps
// for their own photos, so nothing here depends on a paid or outside picture service.
// No screen code here: the same file runs in HQ and in the tests.
(function (root, make) {
  if (typeof module === 'object' && module.exports) module.exports = make();
  else root.LZSiteTemplates = make();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  // words as page text: escaped, with [confirm: …] placeholders highlighted so they are easy to spot
  function txt(s) { return esc(s).replace(/\[confirm:[^\]]*\]/gi, function (m) { return '<mark class="cf">' + m + '</mark>'; }); }
  function paras(s) { return String(s || '').split(/\n\s*\n/).map(function (p) { return p.trim(); }).filter(Boolean).map(function (p) { return '<p>' + txt(p).replace(/\n/g, '<br>') + '</p>'; }).join(''); }
  function digits(s) { var d = String(s || '').replace(/[^\d+]/g, ''); if (/\[confirm/i.test(s || '')) return ''; if (d.charAt(0) === '0' && d.length === 10) d = '233' + d.slice(1); return d.replace(/^\+/, '').length >= 9 ? d.replace(/^\+/, '') : ''; }
  function hex(c, d) { return /^#[0-9a-f]{6}$/i.test(c || '') ? c : d; }
  function hash(s) { var h = 7; for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0; return h; }
  function clone(o) { return JSON.parse(JSON.stringify(o)); }

  // ---------- drawn pictures (stand-ins until the person adds photos) ----------
  var GLYPH = {
    food: '<circle cx="12" cy="13" r="6"/><circle cx="12" cy="13" r="3.2"/><path d="M2.5 4v5.5M4.5 4v5.5M2.5 7.5h2M3.5 9.5V21M21 4c-1.6 1.1-2.2 3.3-2.2 6.5H21V21"/>',
    beauty: '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/><path d="M19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8z"/>',
    church: '<path d="M12 2v6M9.5 4.5h5M4 22V13l8-5 8 5v9M10 22v-5a2 2 0 0 1 4 0v5M2 22h20"/>',
    school: '<path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11v5c0 1.6 2.7 3.2 6 3.2s6-1.6 6-3.2v-5M22 9v6"/>',
    health: '<path d="M12 21s-8-5-8-11a4.5 4.5 0 0 1 8-2.8A4.5 4.5 0 0 1 20 10c0 6-8 11-8 11z"/><path d="M7.5 12h2.5l1.2-2.2 1.8 4 1.2-1.8h2.3"/>',
    shop: '<path d="M5 8h14l-1.2 13H6.2z"/><path d="M9 8V6.5a3 3 0 0 1 6 0V8"/>',
    home: '<path d="M3 11l9-7 9 7"/><path d="M5 9.5V21h14V9.5M10 21v-6h4v6"/>',
    studio: '<path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5M3 17l9 5 9-5"/>',
    hotel: '<path d="M3 20V7M3 14h18v6M21 14v-2a3 3 0 0 0-3-3h-7v5"/><circle cx="7" cy="11" r="2"/>',
    fitness: '<path d="M6.5 7v10M17.5 7v10M3.5 9.5v5M20.5 9.5v5M6.5 12h11"/>'
  };
  function art(kind, slot, c1, c2, corner) {
    var h = hash(slot + kind), g = GLYPH[kind] || GLYPH.studio, circles = '';
    for (var i = 0; i < 4; i++) {
      var cx = (h >> (i * 3)) % 1200, cy = (h >> (i * 5 + 1)) % 800, r = 90 + ((h >> (i * 2)) % 220);
      circles += '<circle cx="' + cx + '" cy="' + cy + '" r="' + r + '" fill="#fff" opacity="' + (0.06 + i * 0.025).toFixed(3) + '"/>';
    }
    var svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 800" preserveAspectRatio="xMidYMid slice"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">' +
      '<stop offset="0" stop-color="' + c1 + '"/><stop offset="1" stop-color="' + c2 + '"/></linearGradient></defs><rect width="1200" height="800" fill="url(#g)"/>' + circles +
      '<g transform="' + (corner ? 'translate(880 70) scale(9)' : 'translate(470 270) scale(11)') + '" fill="none" stroke="#fff" stroke-opacity=".82" stroke-width="1.1" stroke-linecap="round" stroke-linejoin="round">' + g + '</g></svg>';
    return 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
  }

  // ---------- the templates ----------
  // Facts the business must give start as [confirm: …]. "sample" holds the friendly values shown only in the gallery.
  var C = {
    phone: '[confirm: phone number]', whatsapp: '[confirm: WhatsApp number]', email: '[confirm: email address]',
    address: '[confirm: street and area, city]', hours: '[confirm: opening days and hours]'
  };
  var SAMPLE = { phone: '024 000 0000', whatsapp: '024 000 0000', email: 'hello@yourbusiness.com', address: 'Spintex Road, Accra', hours: 'Mon to Sat, 8am to 8pm', price: 'GH₵ 120' };
  function base(o) {
    var d = { name: '', tagline: '', intro: '', cta: 'Chat with us on WhatsApp', about_title: 'About us', about: '', points: [], items: [],
      phone: C.phone, whatsapp: C.whatsapp, email: C.email, address: C.address, hours: C.hours, colors: {}, imgs: {},
      show: { points: true, items: true, about: true, gallery: true, form: true } };
    for (var k in o) d[k] = o[k];
    return d;
  }
  var P = '[confirm: price]';
  var TEMPLATES = [
    { id: 'restaurant', name: 'Restaurant & chop bar', kind: 'Food', blurb: 'Big food photo, menu with prices, order on WhatsApp.', art: 'food',
      head: 'Playfair Display', body: 'Inter', gf: 'Playfair+Display:wght@600;800&family=Inter:wght@400;600;700', hero: 'overlay', items: 'cards', itemImg: true, radius: 16,
      labels: { points: 'Why people come back', items: 'On the menu', item: 'Dish', about: 'Our story', gallery: 'From our kitchen', contact: 'Visit or order', form: 'Book a table or ask a question' },
      data: base({ name: 'Mama Akos Kitchen', tagline: 'Home-cooked Ghanaian food, made fresh every day', intro: 'Jollof, waakye, banku and tilapia, light soup and more, cooked the way you remember. Eat in, pick up or get it delivered.',
        cta: 'Order on WhatsApp', about_title: 'Cooked with love since day one', about: 'We started with one pot and a small table by the roadside. Today we still cook every dish fresh each morning, with local ingredients from the market.\n\nCome hungry, leave happy.',
        points: [{ t: 'Fresh every morning', d: 'Nothing is cooked the day before.' }, { t: 'Fast pick-up', d: 'Order ahead and skip the wait.' }, { t: 'Delivery', d: 'We deliver to nearby areas.' }],
        items: [{ t: 'Jollof rice with chicken', d: 'Smoky party jollof, grilled chicken, salad.', p: P }, { t: 'Waakye special', d: 'Waakye, gari, spaghetti, egg, shito and fish.', p: P },
          { t: 'Banku and tilapia', d: 'Grilled tilapia with pepper and onions.', p: P }, { t: 'Light soup and fufu', d: 'Goat or chicken, slow-cooked.', p: P }],
        colors: { c1: '#B5341D', c2: '#F2A531' } }) },
    { id: 'salon', name: 'Salon, spa & beauty', kind: 'Beauty', blurb: 'Soft, elegant look with a price list and booking form.', art: 'beauty',
      head: 'Playfair Display', body: 'Poppins', gf: 'Playfair+Display:ital,wght@0,600;1,600&family=Poppins:wght@400;500;600', hero: 'split', items: 'list', itemImg: false, radius: 22,
      labels: { points: 'The experience', items: 'Services and prices', item: 'Service', about: 'About the studio', gallery: 'Our work', contact: 'Find us', form: 'Book an appointment' },
      data: base({ name: 'Glow Beauty Lounge', tagline: 'Hair, nails and skin care in a calm, clean space', intro: 'Relax while our trained team takes care of you. Book a time that suits you and walk in to a warm welcome.',
        cta: 'Book on WhatsApp', about_title: 'Time for you', about: 'Glow Beauty Lounge is a friendly studio where every visit feels like a small holiday. We use quality products and keep every tool clean and safe.',
        points: [{ t: 'Trained team', d: 'Skilled stylists and therapists.' }, { t: 'Clean and safe', d: 'Tools cleaned after every client.' }, { t: 'On time', d: 'Book ahead and we are ready for you.' }],
        items: [{ t: 'Wash and blow-dry', d: 'Includes treatment.', p: P }, { t: 'Braids and twists', d: 'Price depends on length.', p: P }, { t: 'Manicure and pedicure', d: 'Gel or regular polish.', p: P },
          { t: 'Facial', d: 'Deep cleanse for all skin types.', p: P }, { t: 'Full-body massage', d: '60 minutes of calm.', p: P }],
        colors: { c1: '#B9707A', c2: '#D8B26E' } }) },
    { id: 'church', name: 'Church & ministry', kind: 'Church', blurb: 'Service times, ministries, events and a welcome message.', art: 'church',
      head: 'Cormorant Garamond', body: 'Lato', gf: 'Cormorant+Garamond:wght@600;700&family=Lato:wght@400;700', hero: 'center', items: 'cards', itemImg: false, radius: 12, dark: true,
      labels: { points: 'Service times', items: 'Our ministries', item: 'Ministry', about: 'Welcome home', gallery: 'Church life', contact: 'Visit us', form: 'Send a prayer request or a question' },
      data: base({ name: 'Grace Chapel International', tagline: 'A family of faith. You are welcome here.', intro: 'Join us this Sunday for worship, the Word and fellowship. Whoever you are and wherever you come from, there is a seat for you.',
        cta: 'Plan your visit', about_title: 'Welcome home', about: 'We are a Bible-believing church that loves God and loves people. Our doors are open to families, students and everyone looking for a church home.\n\nCome as you are.',
        points: [{ t: 'Sunday service', d: '[confirm: time]' }, { t: 'Bible study', d: '[confirm: day and time]' }, { t: 'Prayer meeting', d: '[confirm: day and time]' }],
        items: [{ t: 'Children\'s church', d: 'Fun, safe Bible lessons for kids.' }, { t: 'Youth ministry', d: 'Faith and friendship for teens and young adults.' },
          { t: 'Women\'s fellowship', d: 'Prayer, support and growth together.' }, { t: 'Men\'s fellowship', d: 'Brotherhood, prayer and service.' }],
        colors: { c1: '#1E2F55', c2: '#C9A24B' } }) },
    { id: 'school', name: 'School & training', kind: 'School', blurb: 'Bright and friendly, with classes and an admissions form.', art: 'school',
      head: 'Nunito', body: 'Nunito', gf: 'Nunito:wght@400;700;800;900', hero: 'split', items: 'cards', itemImg: true, radius: 20,
      labels: { points: 'Why parents choose us', items: 'Our classes', item: 'Class', about: 'About the school', gallery: 'School life', contact: 'Visit the school', form: 'Ask about admissions' },
      data: base({ name: 'Bright Future Academy', tagline: 'Where every child learns, plays and grows', intro: 'Small classes, caring teachers and a safe, happy place to learn. Admissions are open for the new term.',
        cta: 'Ask about admissions', about_title: 'Learning that lasts', about: 'We give every child a strong start in reading, numbers and character. Parents get regular updates, and our doors are always open for a visit.',
        points: [{ t: 'Small classes', d: 'Every child gets attention.' }, { t: 'Caring teachers', d: 'Trained and patient.' }, { t: 'Safe campus', d: 'Secure, clean and green.' }],
        items: [{ t: 'Creche and nursery', d: 'Play-based learning for little ones.' }, { t: 'Kindergarten', d: 'Letters, numbers and confidence.' },
          { t: 'Primary', d: 'Strong basics in every subject.' }, { t: 'JHS', d: 'Ready for BECE and beyond.' }],
        colors: { c1: '#1D5FBF', c2: '#F5B722' } }) },
    { id: 'clinic', name: 'Clinic & pharmacy', kind: 'Health', blurb: 'Calm and trustworthy, with services and appointments.', art: 'health',
      head: 'Inter', body: 'Inter', gf: 'Inter:wght@400;600;700;800', hero: 'split', items: 'cards', itemImg: false, radius: 14,
      labels: { points: 'Why patients trust us', items: 'Our services', item: 'Service', about: 'About the clinic', gallery: 'Our facility', contact: 'Find the clinic', form: 'Request an appointment' },
      data: base({ name: 'CarePlus Medical Centre', tagline: 'Friendly care for the whole family', intro: 'See a doctor without the long wait. Our team is here for check-ups, lab tests and everyday health needs.',
        cta: 'Book an appointment', about_title: 'Care you can count on', about: 'CarePlus is a modern clinic with qualified doctors, nurses and lab staff. We take time to listen and explain every step of your care.',
        points: [{ t: 'Qualified team', d: 'Doctors, nurses and lab staff.' }, { t: 'Short waits', d: 'Book ahead and be seen on time.' }, { t: 'Insurance', d: '[confirm: insurance accepted]' }],
        items: [{ t: 'General consultation', d: 'For adults and children.' }, { t: 'Laboratory tests', d: 'Results explained clearly.' }, { t: 'Antenatal care', d: 'Support through pregnancy.' },
          { t: 'Pharmacy', d: 'Medicines on prescription.' }],
        colors: { c1: '#0E7C86', c2: '#5CC0A8' } }) },
    { id: 'shop', name: 'Shop & boutique', kind: 'Shop', blurb: 'Product photos with prices and an order button on each.', art: 'shop',
      head: 'Bebas Neue', body: 'Inter', gf: 'Bebas+Neue&family=Inter:wght@400;600;700', hero: 'bold', items: 'products', itemImg: true, radius: 6,
      labels: { points: 'Shop with us', items: 'New in', item: 'Product', about: 'About the shop', gallery: 'In the shop', contact: 'Visit the shop', form: 'Ask about an item' },
      data: base({ name: 'Kente & Co.', tagline: 'African prints, made to stand out', intro: 'Ready-to-wear and made-to-measure pieces in bold, beautiful prints. Order on WhatsApp and we deliver.',
        cta: 'Order on WhatsApp', about_title: 'Made with pride', about: 'Every piece is cut and sewn by local tailors, with fabric chosen by hand. Tell us your size and we will make it fit.',
        points: [{ t: 'Delivery', d: 'Across the city.' }, { t: 'Made to measure', d: 'Send your size.' }, { t: 'Easy payment', d: '[confirm: payment options]' }],
        items: [{ t: 'Kente wrap dress', d: 'Sizes S to XL.', p: P }, { t: 'Ankara shirt', d: 'Short or long sleeve.', p: P }, { t: 'Print headwrap', d: 'Many colours.', p: P }, { t: 'Matching set', d: 'Top and trousers.', p: P }],
        colors: { c1: '#111111', c2: '#E8A12B' } }) },
    { id: 'realestate', name: 'Real estate & rentals', kind: 'Property', blurb: 'Property cards with price, place and an enquiry form.', art: 'home',
      head: 'Montserrat', body: 'Inter', gf: 'Montserrat:wght@600;700;800&family=Inter:wght@400;600', hero: 'overlay', items: 'listings', itemImg: true, radius: 12,
      labels: { points: 'Why work with us', items: 'Properties', item: 'Property', about: 'About us', gallery: 'Recent homes', contact: 'Talk to us', form: 'Ask about a property' },
      data: base({ name: 'Prime Homes Ghana', tagline: 'Homes and land you can trust', intro: 'Houses, apartments and land for sale and rent, with clear papers and honest prices. Book a viewing today.',
        cta: 'Book a viewing', about_title: 'Honest and clear', about: 'We help families and investors find the right property, check the papers and close the deal with less stress.',
        points: [{ t: 'Checked papers', d: 'Documents reviewed before we list.' }, { t: 'Viewings', d: 'We take you there.' }, { t: 'After sale', d: 'Help with moving in.' }],
        items: [{ t: '3-bedroom house', x: '[confirm: area]', d: '3 beds · 3 baths · parking', p: P }, { t: '2-bedroom apartment', x: '[confirm: area]', d: 'Furnished · for rent', p: P },
          { t: 'Plot of land', x: '[confirm: area]', d: '[confirm: size]', p: P }],
        colors: { c1: '#1F4D3A', c2: '#C8A45C' } }) },
    { id: 'agency', name: 'Agency & portfolio', kind: 'Business', blurb: 'Clean and modern for consultants, creatives and services.', art: 'studio',
      head: 'Space Grotesk', body: 'Inter', gf: 'Space+Grotesk:wght@500;700&family=Inter:wght@400;600', hero: 'bold', items: 'list', itemImg: false, radius: 10,
      labels: { points: 'How we work', items: 'What we do', item: 'Service', about: 'About us', gallery: 'Selected work', contact: 'Start a project', form: 'Tell us about your project' },
      data: base({ name: 'Studio Ama', tagline: 'Design and marketing that grows your business', intro: 'Brand, social media and websites for businesses that want to look as good as they are.',
        cta: 'Start a project', about_title: 'Small team, big care', about: 'We are a small creative team. You work directly with the people doing the work, from the first idea to the final file.',
        points: [{ t: '1. Listen', d: 'We learn your goals.' }, { t: '2. Create', d: 'We design and you give feedback.' }, { t: '3. Launch', d: 'We hand over and support you.' }],
        items: [{ t: 'Brand identity', d: 'Logo, colours and brand guide.' }, { t: 'Social media', d: 'Posts, ads and monthly plans.' }, { t: 'Websites', d: 'Fast, phone-ready sites.' }, { t: 'Photography', d: 'Products and people.' }],
        colors: { c1: '#2B2A6B', c2: '#FF7A59' } }) },
    { id: 'hotel', name: 'Hotel & guest house', kind: 'Hotel', blurb: 'Rooms with prices, things nearby and a booking request.', art: 'hotel',
      head: 'Cormorant Garamond', body: 'Inter', gf: 'Cormorant+Garamond:wght@600;700&family=Inter:wght@400;600', hero: 'overlay', items: 'cards', itemImg: true, radius: 14,
      labels: { points: 'Every stay includes', items: 'Our rooms', item: 'Room', about: 'About the house', gallery: 'Around the house', contact: 'Getting here', form: 'Ask about dates' },
      data: base({ name: 'Palm View Guest House', tagline: 'Quiet rooms, warm welcome', intro: 'Clean, comfortable rooms close to everything you need. Perfect for business trips, family visits and weekends away.',
        cta: 'Check availability', about_title: 'Feel at home', about: 'Palm View is a family-run guest house with a calm garden, friendly staff and a good breakfast to start your day.',
        points: [{ t: 'Free Wi-Fi', d: 'In every room.' }, { t: 'Breakfast', d: '[confirm: included or extra]' }, { t: 'Secure parking', d: 'On site.' }],
        items: [{ t: 'Standard room', d: 'Double bed, air conditioning, en-suite.', p: P }, { t: 'Deluxe room', d: 'King bed, desk and balcony.', p: P }, { t: 'Family suite', d: 'Two rooms, sleeps four.', p: P }],
        colors: { c1: '#5A3E2B', c2: '#D9A55B' } }) },
    { id: 'fitness', name: 'Gym & fitness', kind: 'Fitness', blurb: 'Bold and energetic, with plans, classes and a free trial.', art: 'fitness',
      head: 'Anton', body: 'Inter', gf: 'Anton&family=Inter:wght@400;600;700', hero: 'bold', items: 'cards', itemImg: false, radius: 8, dark: true,
      labels: { points: 'Classes', items: 'Membership plans', item: 'Plan', about: 'About the gym', gallery: 'Inside the gym', contact: 'Come and train', form: 'Ask about a free trial' },
      data: base({ name: 'PowerHouse Fitness', tagline: 'Stronger every week', intro: 'Modern equipment, friendly coaches and classes for every level. Try a free session and see the difference.',
        cta: 'Get a free trial', about_title: 'Train with people who care', about: 'Whether you are starting out or training for a goal, our coaches make a plan with you and keep you going.',
        points: [{ t: 'Strength', d: '[confirm: days and times]' }, { t: 'Aerobics', d: '[confirm: days and times]' }, { t: 'Boxing', d: '[confirm: days and times]' }],
        items: [{ t: 'Day pass', d: 'Train for one day.', p: P }, { t: 'Monthly', d: 'Unlimited gym and classes.', p: P }, { t: 'Personal training', d: 'One-on-one with a coach.', p: P }],
        colors: { c1: '#E63946', c2: '#FFB703' } }) }
  ];
  function get(id) { for (var i = 0; i < TEMPLATES.length; i++) if (TEMPLATES[i].id === id) return TEMPLATES[i]; return null; }
  // a fresh copy of a template's starting data, with the business name filled in when given
  function start(id, name) { var t = get(id); if (!t) return null; var d = clone(t.data); d.tpl = id; if (name) d.name = String(name).slice(0, 120); return d; }
  // gallery: show friendly sample facts instead of [confirm: …]
  function sampled(d) {
    var s = clone(d);
    ['phone', 'whatsapp', 'email', 'address', 'hours'].forEach(function (k) { if (/\[confirm/i.test(s[k] || '')) s[k] = SAMPLE[k]; });
    var fix = function (v, f) { return /\[confirm/i.test(v || '') ? f : v; };
    (s.items || []).forEach(function (it, i) { it.p = fix(it.p, 'GH₵ ' + (120 + i * 85)); it.x = fix(it.x, ['East Legon', 'Tema Community 25', 'Kasoa'][i % 3]); it.d = fix(it.d, '100 × 70 ft'); });
    var PS = { '[confirm: time]': 'Sundays, 9:00 am', '[confirm: day and time]': 'Wednesdays, 6:30 pm', '[confirm: days and times]': 'Mon, Wed and Fri, 6 am', '[confirm: insurance accepted]': 'NHIS and private insurance' };
    (s.points || []).forEach(function (p) { p.d = fix(p.d, PS[p.d] || 'Ask us'); });
    return s;
  }

  // ---------- the page ----------
  function imgTag(d, t, slot, cls, alt, c1, c2) {
    var own = d.imgs && d.imgs[slot], src = own || art(t.art, slot, c1, c2, slot === 'hero' && t.hero === 'overlay');
    return '<img class="' + cls + '" src="' + esc(src) + '" alt="' + esc(alt) + '" data-lz-img="' + slot + '"' + (own ? '' : ' data-lz-art="1"') + ' loading="lazy">';
  }
  function render(id, data, opt) {
    var t = get(id || (data && data.tpl)); if (!t) throw new Error('Unknown template.');
    opt = opt || {};
    var d = opt.sample ? sampled(data) : data, L = t.labels, sh = d.show || {};
    var c1 = hex(d.colors && d.colors.c1, t.data.colors.c1), c2 = hex(d.colors && d.colors.c2, t.data.colors.c2), dark = !!t.dark;
    var name = d.name || 'Your business', wa = digits(d.whatsapp), tel = String(d.phone || '').replace(/[^\d+]/g, '');
    var waLink = wa ? 'https://wa.me/' + wa + '?text=' + encodeURIComponent('Hello ' + name + ', ') : '#contact';
    var items = (d.items || []).filter(function (x) { return x && (x.t || x.d); }).slice(0, 8), points = (d.points || []).filter(function (x) { return x && (x.t || x.d); }).slice(0, 4);
    var bg = dark ? '#0F1220' : '#FFFFFF', bg2 = dark ? '#171B2E' : '#F7F4EF', ink = dark ? '#F3F1EC' : '#171615', mut = dark ? '#B9B6C6' : '#5F5A53', line = dark ? '#2A2F48' : '#E7E1D8';
    if (id === 'fitness') { bg = '#0D0D0F'; bg2 = '#18181C'; line = '#2A2A30'; mut = '#B4B4BC'; }
    var r = t.radius, hf = "'" + t.head + "', Georgia, serif", bf = "'" + t.body + "', system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif";
    if (/Inter|Montserrat|Nunito|Space Grotesk|Bebas|Anton|Poppins/.test(t.head)) hf = "'" + t.head + "', system-ui, sans-serif";
    var css = ':root{--c1:' + c1 + ';--c2:' + c2 + ';--bg:' + bg + ';--bg2:' + bg2 + ';--ink:' + ink + ';--mut:' + mut + ';--line:' + line + ';--r:' + r + 'px;--hf:' + hf + ';--bf:' + bf + '}' +
      '*{box-sizing:border-box}html{scroll-behavior:smooth}body{margin:0;background:var(--bg);color:var(--ink);font-family:var(--bf);font-size:16px;line-height:1.6;-webkit-font-smoothing:antialiased}' +
      'img{max-width:100%;display:block}a{color:inherit}h1,h2,h3{font-family:var(--hf);line-height:1.12;margin:0 0 .4em;font-weight:700}' +
      'h1{font-size:clamp(34px,8vw,64px)}h2{font-size:clamp(26px,5.5vw,40px)}h3{font-size:19px}p{margin:0 0 1em}.wrap{max-width:1120px;margin:0 auto;padding:0 20px}' +
      'mark.cf{background:#FFE58A;color:#3A2E00;border-radius:4px;padding:0 3px}' +
      '.btn{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:48px;padding:12px 22px;border-radius:calc(var(--r)*.7 + 4px);background:var(--c1);color:#fff;text-decoration:none;font-weight:700;border:0;font-family:var(--bf);font-size:16px;cursor:pointer}' +
      '.btn.alt{background:transparent;color:inherit;box-shadow:inset 0 0 0 2px currentColor}.btn.acc{background:var(--c2);color:#14110d}' +
      'header.top{position:sticky;top:0;z-index:20;background:' + (dark ? 'rgba(15,18,32,.92)' : 'rgba(255,255,255,.94)') + ';backdrop-filter:blur(8px);border-bottom:1px solid var(--line)}' +
      'header.top .wrap{display:flex;align-items:center;gap:16px;min-height:64px}.logo{font-family:var(--hf);font-weight:800;font-size:21px;text-decoration:none;flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
      'nav.links{display:none;gap:22px;font-size:15px}nav.links a{text-decoration:none;color:var(--mut)}nav.links a:hover{color:var(--ink)}header.top .btn{min-height:42px;padding:9px 16px;font-size:14px}' +
      '@media(min-width:820px){nav.links{display:flex}}' +
      'section{padding:64px 0}.alt-bg{background:var(--bg2)}.kicker{color:var(--c1);font-weight:700;text-transform:uppercase;letter-spacing:.12em;font-size:13px;margin-bottom:10px}' + (dark ? '.kicker{color:var(--c2)}' : '') +
      '.lead{font-size:clamp(17px,2.4vw,20px);color:var(--mut);max-width:620px}.acts{display:flex;flex-wrap:wrap;gap:12px;margin-top:22px}' +
      // heroes
      '.hero-o{position:relative;min-height:min(86vh,720px);display:flex;align-items:flex-end;color:#fff;overflow:hidden}.hero-o>img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}' +
      '.hero-o::after{content:"";position:absolute;inset:0;background:linear-gradient(180deg,rgba(0,0,0,.12) 0%,rgba(0,0,0,.62) 70%)}.hero-o .wrap{position:relative;z-index:1;padding-top:120px;padding-bottom:56px}.hero-o .lead{color:rgba(255,255,255,.9)}.hero-o .kicker{color:var(--c2)}' +
      '.hero-s{padding:44px 0 56px;background:linear-gradient(180deg,var(--bg2),var(--bg))}.hero-s .grid{display:grid;gap:28px;align-items:center}.hero-s .pic{position:relative}' +
      '.hero-s .pic img{width:100%;aspect-ratio:4/3.4;object-fit:cover;border-radius:calc(var(--r)*1.6)}.hero-s .pic::before{content:"";position:absolute;width:46%;aspect-ratio:1;border-radius:50%;background:var(--c2);opacity:.35;right:-14px;top:-18px;z-index:-1}' +
      '@media(min-width:820px){.hero-s .grid{grid-template-columns:1.05fr .95fr;gap:48px}.hero-s{padding:72px 0 80px}}' +
      '.hero-c{text-align:center;color:#fff;background:radial-gradient(circle at 50% 0%,var(--c1),#0B0F1F 75%);padding:80px 0 0}.hero-c .lead{margin:0 auto;color:rgba(255,255,255,.85)}.hero-c .acts{justify-content:center}' +
      '.hero-c .banner{margin-top:48px}.hero-c .banner img{width:100%;max-height:420px;object-fit:cover;border-radius:var(--r) var(--r) 0 0}.hero-c .kicker{color:var(--c2)}' +
      '.hero-b{padding:56px 0 40px}.hero-b h1{font-size:clamp(46px,12vw,110px);letter-spacing:' + (t.head === 'Bebas Neue' || t.head === 'Anton' ? '.01em' : '-.02em') + ';text-transform:' + (t.head === 'Bebas Neue' || t.head === 'Anton' ? 'uppercase' : 'none') + '}' +
      '.hero-b h1 span{color:var(--c2)}.hero-b .two{display:grid;grid-template-columns:1.4fr 1fr;gap:12px;margin-top:34px}.hero-b .two img{width:100%;height:clamp(180px,40vw,420px);object-fit:cover;border-radius:var(--r)}' +
      // points
      '.points{display:grid;gap:14px;grid-template-columns:repeat(auto-fit,minmax(200px,1fr))}.point{background:var(--bg);border:1px solid var(--line);border-radius:var(--r);padding:20px}.point b{display:block;font-size:17px;margin-bottom:4px;font-family:var(--hf)}.point span{color:var(--mut);font-size:15px}' +
      '.point::before{content:"";display:block;width:34px;height:4px;border-radius:4px;background:var(--c2);margin-bottom:14px}' +
      // items
      '.head{display:flex;justify-content:space-between;align-items:flex-end;gap:16px;flex-wrap:wrap;margin-bottom:26px}.head h2{margin:0}' +
      '.cards{display:grid;gap:18px;grid-template-columns:repeat(auto-fill,minmax(240px,1fr))}.card{background:var(--bg);border:1px solid var(--line);border-radius:var(--r);overflow:hidden;display:flex;flex-direction:column}' +
      '.card img{width:100%;aspect-ratio:4/3;object-fit:cover}.card .in{padding:18px;display:flex;flex-direction:column;gap:6px;flex:1}.card .in p{color:var(--mut);margin:0;font-size:15px}.price{font-weight:800;color:var(--c1);font-size:17px}' + (dark ? '.price{color:var(--c2)}' : '') +
      '.card .tag{font-size:13px;color:var(--mut);display:flex;gap:6px;align-items:center}.card .in .btn{margin-top:auto;min-height:44px;font-size:15px}.badge{position:relative}.badge .price{position:absolute;left:12px;top:12px;background:var(--c1);color:#fff;padding:6px 12px;border-radius:999px;font-size:15px}' +
      '.list{display:grid;gap:0;border-top:1px solid var(--line)}.row{display:flex;gap:16px;justify-content:space-between;align-items:baseline;padding:18px 0;border-bottom:1px solid var(--line)}.row b{font-family:var(--hf);font-size:19px}.row p{margin:2px 0 0;color:var(--mut);font-size:15px}.row .price{white-space:nowrap}' +
      '@media(min-width:820px){.list.two{grid-template-columns:1fr 1fr;column-gap:48px}}' +
      // about, gallery, contact
      '.about{display:grid;gap:28px;align-items:center}.about img{width:100%;aspect-ratio:5/4;object-fit:cover;border-radius:var(--r)}@media(min-width:820px){.about{grid-template-columns:1fr 1fr;gap:56px}}.about p{color:var(--mut)}' +
      '.gal{display:grid;gap:12px;grid-template-columns:1fr 1fr}.gal img{width:100%;height:100%;aspect-ratio:1;object-fit:cover;border-radius:var(--r)}.gal img:first-child{grid-column:span 2;aspect-ratio:2/1}' +
      '@media(min-width:820px){.gal{grid-template-columns:2fr 1fr 1fr}.gal img:first-child{grid-column:auto;aspect-ratio:auto}}' +
      '.contact{display:grid;gap:28px}@media(min-width:820px){.contact{grid-template-columns:1fr 1.1fr;gap:48px}}.facts{list-style:none;margin:0;padding:0;display:grid;gap:14px}' +
      '.facts li{display:flex;gap:12px;align-items:flex-start}.facts small{display:block;color:var(--mut);font-size:13px;text-transform:uppercase;letter-spacing:.06em}.facts .dot{width:10px;height:10px;border-radius:50%;background:var(--c2);margin-top:9px;flex:none}' +
      'form.ask{background:var(--bg);border:1px solid var(--line);border-radius:var(--r);padding:22px;display:grid;gap:12px}form.ask h3{margin:0 0 4px}' +
      'form.ask label{display:grid;gap:5px;font-size:14px;font-weight:600}form.ask input,form.ask textarea{font:inherit;font-weight:400;padding:12px 14px;border:1px solid var(--line);border-radius:10px;background:' + (dark ? '#0F1220' : '#fff') + ';color:var(--ink);width:100%}' +
      'footer{padding:28px 0 90px;border-top:1px solid var(--line);color:var(--mut);font-size:14px}footer .wrap{display:flex;flex-wrap:wrap;justify-content:space-between;gap:10px}' +
      '.wa{position:fixed;right:16px;bottom:16px;z-index:30;width:58px;height:58px;border-radius:50%;background:#25D366;display:grid;place-items:center;box-shadow:0 6px 20px rgba(0,0,0,.25)}.wa svg{width:30px;height:30px}' +
      '.draft{position:fixed;left:10px;bottom:10px;z-index:30;background:rgba(0,0,0,.7);color:#fff;font:600 11px/1 system-ui,sans-serif;padding:6px 9px;border-radius:6px}';

    var nav = [];
    if (sh.items !== false && items.length) nav.push(['#items', L.items]);
    if (sh.about !== false) nav.push(['#about', L.about]);
    if (sh.gallery !== false) nav.push(['#gallery', L.gallery]);
    nav.push(['#contact', 'Contact']);
    var ctaHref = wa ? waLink : '#contact';
    var h = '<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">' +
      '<title>' + esc(name + (d.tagline ? ' | ' + d.tagline : '')) + '</title><meta name="description" content="' + esc(d.intro || d.tagline || name) + '">' +
      '<meta property="og:title" content="' + esc(name) + '"><meta name="theme-color" content="' + c1 + '">' +
      '<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>' +
      '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=' + t.gf + '&display=swap"><style>' + css + '</style></head><body>';
    h += '<header class="top"><div class="wrap"><a class="logo" href="#top" data-lz-f="name">' + txt(name) + '</a><nav class="links" aria-label="Main">' +
      nav.map(function (n) { return '<a href="' + n[0] + '">' + esc(n[1]) + '</a>'; }).join('') + '</nav><a class="btn" href="' + esc(ctaHref) + '" data-lz-f="cta">' + txt(d.cta || 'Contact us') + '</a></div></header><main id="top">';

    var heroWords = '<div class="kicker" data-lz-f="name">' + txt(name) + '</div><h1 data-lz-f="tagline">' + txt(d.tagline || name) + '</h1><p class="lead" data-lz-f="intro">' + txt(d.intro) + '</p>' +
      '<div class="acts"><a class="btn' + (t.hero === 'overlay' || t.hero === 'center' ? ' acc' : '') + '" href="' + esc(ctaHref) + '" data-lz-f="cta">' + txt(d.cta || 'Contact us') + '</a>' +
      (sh.items !== false && items.length ? '<a class="btn alt" href="#items">' + esc(L.items) + '</a>' : '') + '</div>';
    if (t.hero === 'overlay') h += '<section class="hero-o" style="padding:0">' + imgTag(d, t, 'hero', '', name, c1, c2) + '<div class="wrap">' + heroWords + '</div></section>';
    else if (t.hero === 'split') h += '<section class="hero-s"><div class="wrap grid"><div>' + heroWords + '</div><div class="pic">' + imgTag(d, t, 'hero', '', name, c1, c2) + '</div></div></section>';
    else if (t.hero === 'center') h += '<section class="hero-c"><div class="wrap">' + heroWords + '<div class="banner">' + imgTag(d, t, 'hero', '', name, c1, c2) + '</div></div></section>';
    else {
      var words = String(d.tagline || name).split(' '), last = words.pop();
      h += '<section class="hero-b"><div class="wrap"><div class="kicker" data-lz-f="name">' + txt(name) + '</div><h1 data-lz-f="tagline">' + txt(words.join(' ')) + (words.length ? ' ' : '') + '<span>' + txt(last) + '</span></h1>' +
        '<p class="lead" data-lz-f="intro">' + txt(d.intro) + '</p><div class="acts"><a class="btn" href="' + esc(ctaHref) + '" data-lz-f="cta">' + txt(d.cta || 'Contact us') + '</a>' +
        (sh.items !== false && items.length ? '<a class="btn alt" href="#items">' + esc(L.items) + '</a>' : '') + '</div>' +
        '<div class="two">' + imgTag(d, t, 'hero', '', name, c1, c2) + imgTag(d, t, 'hero2', '', name, c2, c1) + '</div></div></section>';
    }

    if (sh.points !== false && points.length) h += '<section class="alt-bg"><div class="wrap"><div class="kicker">' + esc(L.points) + '</div><div class="points">' +
      points.map(function (p, i) { return '<div class="point" data-lz-f="points.' + i + '"><b>' + txt(p.t) + '</b><span>' + txt(p.d) + '</span></div>'; }).join('') + '</div></div></section>';

    if (sh.items !== false && items.length) {
      h += '<section id="items"><div class="wrap"><div class="head"><div><div class="kicker">' + esc(name) + '</div><h2>' + esc(L.items) + '</h2></div>' +
        (wa ? '<a class="btn alt" href="' + esc(waLink) + '">' + esc(d.cta || 'Contact us') + '</a>' : '') + '</div>';
      if (t.items === 'list') h += '<div class="list' + (items.length > 4 ? ' two' : '') + '">' + items.map(function (x, i) {
        return '<div class="row" data-lz-f="items.' + i + '"><div><b>' + txt(x.t) + '</b>' + (x.d ? '<p>' + txt(x.d) + '</p>' : '') + '</div>' + (x.p ? '<span class="price">' + txt(x.p) + '</span>' : '') + '</div>';
      }).join('') + '</div>';
      else h += '<div class="cards">' + items.map(function (x, i) {
        var pic = t.itemImg ? (t.items === 'listings' ? '<div class="badge">' + imgTag(d, t, 'i' + i, '', x.t, i % 2 ? c2 : c1, i % 2 ? c1 : c2) + (x.p ? '<span class="price">' + txt(x.p) + '</span>' : '') + '</div>' : imgTag(d, t, 'i' + i, '', x.t, i % 2 ? c2 : c1, i % 2 ? c1 : c2)) : '';
        var buy = (t.items === 'products' || t.items === 'listings') && wa ? '<a class="btn" href="https://wa.me/' + wa + '?text=' + encodeURIComponent('Hello ' + name + ', I am interested in: ' + (x.t || '')) + '">' + (t.items === 'listings' ? 'Ask about it' : 'Order') + '</a>' : '';
        return '<article class="card" data-lz-f="items.' + i + '">' + pic + '<div class="in">' + (x.x ? '<span class="tag">' + txt(x.x) + '</span>' : '') + '<h3>' + txt(x.t) + '</h3>' + (x.d ? '<p>' + txt(x.d) + '</p>' : '') +
          (x.p && t.items !== 'listings' ? '<span class="price">' + txt(x.p) + '</span>' : '') + buy + '</div></article>';
      }).join('') + '</div>';
      h += '</div></section>';
    }
    if (sh.about !== false) h += '<section id="about" class="alt-bg"><div class="wrap about">' + imgTag(d, t, 'about', '', 'About ' + name, c2, c1) +
      '<div><div class="kicker">' + esc(L.about) + '</div><h2 data-lz-f="about_title">' + txt(d.about_title || L.about) + '</h2><div data-lz-f="about">' + paras(d.about) + '</div>' +
      '<div class="acts"><a class="btn" href="' + esc(ctaHref) + '">' + txt(d.cta || 'Contact us') + '</a></div></div></div></section>';
    if (sh.gallery !== false) h += '<section id="gallery"><div class="wrap"><div class="kicker">' + esc(name) + '</div><h2>' + esc(L.gallery) + '</h2><div class="gal" style="margin-top:22px">' +
      ['g0', 'g1', 'g2'].map(function (g, i) { return imgTag(d, t, g, '', L.gallery + ' ' + (i + 1), i === 1 ? c2 : c1, i === 1 ? c1 : c2); }).join('') + '</div></div></section>';

    var facts = [['Phone', d.phone, tel && !/\[confirm/i.test(d.phone || '') ? 'tel:' + tel : ''], ['WhatsApp', d.whatsapp, wa ? waLink : ''], ['Email', d.email, /^[^\s@\[]+@[^\s@]+\.[a-z]{2,}$/i.test(d.email || '') ? 'mailto:' + d.email : ''],
      ['Address', d.address, ''], ['Hours', d.hours, '']].filter(function (f) { return f[1]; });
    h += '<section id="contact" class="alt-bg"><div class="wrap contact"><div><div class="kicker">' + esc(L.contact) + '</div><h2>' + esc(L.contact) + '</h2><ul class="facts">' +
      facts.map(function (f) { return '<li data-lz-f="' + f[0].toLowerCase() + '"><span class="dot"></span><div><small>' + f[0] + '</small>' + (f[2] ? '<a href="' + esc(f[2]) + '">' + txt(f[1]) + '</a>' : txt(f[1])) + '</div></li>'; }).join('') + '</ul></div>';
    if (sh.form !== false) h += '<form class="ask" name="' + esc(L.form) + '" action="#" onsubmit="return false"><h3>' + esc(L.form) + '</h3>' +
      '<label>Your name<input name="Name" autocomplete="name" required></label><label>Phone or email<input name="Phone or email" required></label>' +
      '<label>Message<textarea name="Message" rows="4" required></textarea></label><button class="btn" type="submit">Send</button></form>';
    h += '</div></section></main><footer><div class="wrap"><span>© ' + new Date().getFullYear() + ' ' + txt(name) + '</span><span data-lz-f="address">' + txt(d.address || '') + '</span></div></footer>';
    if (wa) h += '<a class="wa" href="' + esc(waLink) + '" aria-label="Chat on WhatsApp"><svg viewBox="0 0 24 24" fill="#fff" aria-hidden="true"><path d="M12 2a10 10 0 0 0-8.6 15.1L2 22l5-1.3A10 10 0 1 0 12 2zm0 18.2a8.2 8.2 0 0 1-4.2-1.2l-.3-.2-3 .8.8-2.9-.2-.3A8.2 8.2 0 1 1 12 20.2zm4.5-6.1c-.2-.1-1.5-.7-1.7-.8-.2-.1-.4-.1-.6.1l-.8 1c-.1.2-.3.2-.5.1a6.7 6.7 0 0 1-3.3-2.9c-.2-.4.2-.4.7-1.3.1-.2 0-.3 0-.4l-.8-1.8c-.2-.5-.4-.4-.6-.4h-.5a1 1 0 0 0-.7.3 3 3 0 0 0-.9 2.2 5.2 5.2 0 0 0 1.1 2.7 11.9 11.9 0 0 0 4.6 4c1.7.7 2.4.8 3.2.7a2.8 2.8 0 0 0 1.8-1.3 2.3 2.3 0 0 0 .2-1.3c-.1-.1-.2-.2-.5-.3z"/></svg></a>';
    h += '<div class="draft">Draft prototype · Lytmoz</div>';
    var keep = clone(d); delete keep.imgs; keep.tpl = t.id; keep.v = 1;
    h += '<script type="application/json" id="lz-site-data">' + JSON.stringify(keep).replace(/</g, '\\u003c') + '</script>';
    return h + '</body></html>\n';
  }

  // Read the data back from a page made here (for "Edit words and pictures"). Returns null for other pages.
  function parse(html) {
    var m = /<script type="application\/json" id="lz-site-data">([\s\S]*?)<\/script>/.exec(html || '');
    if (!m) return null;
    var d; try { d = JSON.parse(m[1]); } catch (e) { return null; }
    if (!d || !get(d.tpl)) return null;
    d.imgs = {};
    var re = /<img\b[^>]*>/gi, tag;
    while ((tag = re.exec(html))) {
      var s = tag[0], slot = /data-lz-img="([a-z0-9]+)"/.exec(s), src = /\ssrc="([^"]*)"/.exec(s);
      if (!slot || !src || /data-lz-art="1"/.test(s)) continue;
      d.imgs[slot[1]] = src[1].replace(/&amp;/g, '&').replace(/&quot;/g, '"');
    }
    return d;
  }
  // the picture slots a template uses, with friendly names, in page order
  function slots(id, data) {
    var t = get(id); if (!t) return [];
    var out = [['hero', 'Top picture']];
    if (t.hero === 'bold') out.push(['hero2', 'Second top picture']);
    if (t.itemImg) (data && data.items || []).slice(0, 8).forEach(function (x, i) { out.push(['i' + i, t.labels.item + ': ' + (x.t || i + 1)]); });
    out.push(['about', 'About picture'], ['g0', 'Gallery picture 1'], ['g1', 'Gallery picture 2'], ['g2', 'Gallery picture 3']);
    return out;
  }
  // "[confirm: …]" placeholders still in the words, so the editor can list what is left to fill in
  function todo(data) {
    var out = [], walk = function (v, where) {
      if (typeof v === 'string') { if (/\[confirm/i.test(v)) out.push(where); }
      else if (v && typeof v === 'object') Object.keys(v).forEach(function (k) { if (k !== 'imgs' && k !== 'colors' && k !== 'show') walk(v[k], where ? where + '.' + k : k); });
    };
    walk(data, ''); return out;
  }
  var KINDS = TEMPLATES.map(function (t) { return t.kind; }).filter(function (k, i, a) { return a.indexOf(k) === i; });
  return { TEMPLATES: TEMPLATES, KINDS: KINDS, get: get, start: start, render: render, parse: parse, slots: slots, todo: todo, art: art, digits: digits, esc: esc };
});
