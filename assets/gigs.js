/* Lytmoz gig menu: every managed gig, its three levels and prices (Ghana cedis).
   Yearly price = 10 x monthly (2 months free). Gigs with setup:true add a one-time
   GH₵500 setup fee on monthly plans only; yearly plans pay no setup fee.
   Used by /gigs/ (full menu and order form) and the home page (summaries). */
(function () {
  var SETUP_FEE = 500;
  var groups = [
    { id: 'sell', title: 'Sell faster', text: 'Gigs that move your product, like stock in your shop, warehouse or factory that isn\'t selling.' },
    { id: 'found', title: 'Get found online', text: 'Be easy to find on Google, WhatsApp and the web.' },
    { id: 'content', title: 'Content and design', text: 'Fresh designs, photos, videos and posts every month.' },
    { id: 'admin', title: 'Run your business', text: 'Email, customer records, bookings and an online shop, kept running for you.' }
  ];
  function L(price, inc) { return { price: price, inc: inc }; }
  var gigs = [
    // Sell faster: gigs a business buys to move stock that isn't selling
    { id: 'move-stock', group: 'sell', name: 'Move my stock', short: 'Stock not moving? We push it to buyers every day.',
      levels: [L(600, ['60 product pushes a month on WhatsApp status, groups and social pages', 'People who ask sent straight to you']),
               L(1500, ['150 product pushes a month on WhatsApp status, groups and social pages', 'Interested buyers followed up', 'People who ask sent straight to you']),
               L(3500, ['400 product pushes a month on WhatsApp status, groups and social pages', 'Interested buyers followed up', 'People who ask sent straight to you', 'Weekly report of buyers reached and contacted'])],
      need: 'Product photos, prices, how much stock you have and how buyers reach you. You set the prices and deliver the orders; Lytmoz holds no stock or customer money.' },
    { id: 'sell-fast', group: 'sell', name: 'Sell-fast gig', short: 'One gig to clear stock fast: pushes, designs, ads and follow-up.',
      levels: [L(1000, ['60 product pushes a month', '8 designs a month', 'Ads on 1 platform']),
               L(2500, ['150 product pushes a month', '16 designs and 2 short videos a month', 'Ads on 2 platforms', 'WhatsApp chats answered 3 hours a day']),
               L(5500, ['400 product pushes a month', '30 designs and 6 short videos a month', 'Ads on 3 platforms', 'WhatsApp chats answered every day', 'Weekly report of buyers reached and contacted'])],
      need: 'Product photos, prices and access to your WhatsApp Business. Ad spend is paid by you straight to the ad platform.' },
    { id: 'find-buyers', group: 'sell', name: 'Find new buyers', short: 'New possible buyers for your product, found every month.',
      levels: [L(150, ['100 new possible buyers a month', 'Kept in your customer list']),
               L(350, ['300 new possible buyers a month', 'Kept in your customer list']),
               L(700, ['800 new possible buyers a month', 'Kept in your customer list', 'Sorted by area and interest'])],
      need: 'Who your best buyers are. Contacts come from public business directories and people who sign up through your forms and posts. No bought lists.' },
    { id: 'campaigns', group: 'sell', name: 'Email and SMS campaigns', short: 'Offers written, designed and sent to your customers.',
      levels: [L(100, ['2 email campaigns a month', 'Unsubscribe link and results summary']),
               L(250, ['4 email campaigns a month', '1 SMS blast a month', 'Results summary']),
               L(500, ['8 email campaigns a month', '2 SMS blasts a month', 'Results summary'])],
      need: 'Your customer list of people who agreed to hear from you. SMS sending costs are yours.' },
    { id: 'whatsapp-desk', group: 'sell', name: 'WhatsApp sales desk', short: 'We answer your WhatsApp chats and follow up buyers.',
      levels: [L(250, ['Chats answered 3 hours a day, Monday to Friday', 'Prices sent and buyers followed up']),
               L(500, ['Chats answered 8 AM to 5 PM, Monday to Saturday', 'Prices sent and buyers followed up']),
               L(900, ['Chats answered 8 AM to 8 PM, every day', 'Prices sent and buyers followed up', 'Weekly chat report'])],
      need: 'Access to your WhatsApp Business, your prices and your delivery details.' },
    { id: 'ads', group: 'sell', name: 'Ads management', short: 'Ads for your product, designed, targeted and checked every week.',
      levels: [L(300, ['Facebook and Instagram ads', 'Ad designs and targeting', 'Weekly checks, monthly report']),
               L(600, ['Facebook, Instagram and TikTok ads', 'Ad designs and targeting', 'Weekly checks, monthly report']),
               L(1200, ['Facebook, Instagram, TikTok and Google ads', 'Ad designs and targeting', 'Weekly checks, monthly report'])],
      need: 'Access to your pages. Ad spend is paid by you straight to the ad platform.' },
    // Get found online
    { id: 'google', group: 'found', name: 'Google listing care', short: 'Your business on Google Maps and Search, kept current.',
      levels: [L(50, ['Google profile set up or claimed', 'Hours, photos and contacts kept current']),
               L(120, ['Everything in Basic', '4 posts a month', 'Replies to reviews']),
               L(250, ['Everything in Standard', 'Weekly posts', 'Monthly report'])],
      need: 'Your business address, opening hours and a few photos.' },
    { id: 'whatsapp-shop', group: 'found', name: 'WhatsApp Business shop', short: 'Your catalogue on WhatsApp, kept up to date.',
      levels: [L(80, ['Catalogue with up to 20 products', 'Greeting and quick replies']),
               L(180, ['Up to 60 products', 'Price updates']),
               L(350, ['Up to 150 products', '4 broadcast messages a month'])],
      need: 'Your WhatsApp Business number, product photos and prices.' },
    { id: 'property', group: 'found', name: 'Property listings', short: 'A listings page for agents and landlords.',
      levels: [L(150, ['Up to 10 properties', 'Photos and a WhatsApp enquiry button', 'Updated weekly']),
               L(350, ['Up to 40 properties', 'Photos and a WhatsApp enquiry button', 'Updated weekly']),
               L(700, ['Unlimited properties', 'Updated weekly', 'New listings shared on social media'])],
      need: 'Property photos, prices and locations.' },
    { id: 'website', group: 'found', name: 'Website on a plan', short: 'A website built for you and kept running.', setup: true,
      levels: [L(200, ['1-page website', 'Hosting, your domain and the padlock', '2 small updates a month']),
               L(450, ['Up to 5 pages', 'Contact form', '2 blog posts a month']),
               L(900, ['Up to 10 pages', 'Bookings or enquiry forms', 'Monthly report'])],
      need: 'Your logo, photos and what you sell. Your domain name is your own cost.' },
    // Content and design
    { id: 'design', group: 'content', name: 'Design on call', short: 'Flyers, price lists, status posts and banners.',
      levels: [L(100, ['4 designs a month']), L(250, ['10 designs a month']), L(500, ['25 designs a month'])],
      need: 'Your logo and what each design is for.' },
    { id: 'photos', group: 'content', name: 'Product photos and videos', short: 'Your product photos and short videos, edited.',
      levels: [L(150, ['10 edited product photos a month']), L(400, ['30 photos and 4 short videos a month']), L(800, ['60 photos and 10 short videos a month'])],
      need: 'Your products or your own photos of them.' },
    { id: 'social', group: 'content', name: 'Social media management', short: 'Facebook and Instagram run for you.',
      levels: [L(150, ['8 designed posts a month', 'Captions and scheduling']),
               L(400, ['16 designed posts a month', 'Comment replies', 'Monthly report']),
               L(900, ['30 designed posts a month', '4 short videos', 'TikTok added', 'Monthly report'])],
      need: 'Access to your pages and what you want people to know.' },
    // Run your business
    { id: 'email-admin', group: 'admin', name: 'Business email and admin', short: 'Email on your own domain and tidy records.',
      levels: [L(50, ['Up to 3 email addresses on your domain', 'Delivered to your Gmail']),
               L(120, ['Everything in Basic', 'Tidy customer list', 'Monthly sales summary']),
               L(300, ['Everything in Standard', 'Bookings or appointments', 'Staff logins'])],
      need: 'Your domain name, or we help you choose one at your own cost.' },
    { id: 'shop', group: 'admin', name: 'Online shop and orders', short: 'An online shop with Mobile Money and card checkout.', setup: true,
      levels: [L(300, ['Up to 30 products', 'Mobile Money and card checkout', 'Order alerts', 'Product and stock updates by Lytmoz']),
               L(650, ['Up to 150 products', 'Mobile Money and card checkout', 'Order alerts', 'Product and stock updates by Lytmoz']),
               L(1200, ['Up to 500 products', 'Mobile Money and card checkout', 'Order alerts', 'Product and stock updates by Lytmoz'])],
      need: 'Product photos and prices. Checkout uses your own Paystack account, and Paystack fees are yours.' }
  ];
  var ladder = [
    { id: 'fresh-1', step: 1, name: 'Get started', price: 100, adds: ['Logo', 'WhatsApp Business set up', 'Google listing', '4 designs a month'] },
    { id: 'fresh-2', step: 2, name: 'Get seen', price: 250, adds: ['Facebook and Instagram pages', '8 posts a month', 'A 1-page website'] },
    { id: 'fresh-3', step: 3, name: 'Start selling', price: 500, adds: ['Online shop with up to 30 products', 'Mobile Money checkout', 'Order alerts'] },
    { id: 'fresh-4', step: 4, name: 'Grow', price: 1000, adds: ['16 posts a month', 'Monthly report', 'A monthly planning call with Lytmoz'] }
  ];
  var LEVELS = ['Basic', 'Standard', 'Premium'];
  function cedis(n) { return 'GH₵' + Number(n).toLocaleString('en-GB'); }
  function yearly(m) { return m * 10; }
  function fromPrice(g) { return g.levels[0].price; }
  window.LZ_GIGS = { SETUP_FEE: SETUP_FEE, groups: groups, gigs: gigs, ladder: ladder, LEVELS: LEVELS, cedis: cedis, yearly: yearly, fromPrice: fromPrice };
})();
