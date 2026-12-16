(function () {
  var original = window.supabase.createClient;

  function query(data) {
    var proxy;
    proxy = new Proxy(function () {}, {
      get: function (_, key) {
        if (key === 'then') return function (resolve, reject) {
          return Promise.resolve({ data: data, error: null }).then(resolve, reject);
        };
        if (key === 'insert' || key === 'upsert' || key === 'update' || key === 'delete') {
          return function () {
            window.__TRANSFER_WRITES.push(key);
            return proxy;
          };
        }
        return function () { return proxy; };
      },
      apply: function () { return proxy; }
    });
    return proxy;
  }

  window.supabase.createClient = function () {
    var client = original.apply(this, arguments);
    var from = client.from.bind(client);
    window.__TRANSFER_WRITES = [];
    client.from = function (table) {
      if (table === 'gov_security_events') {
        return query([{ id: 17, at: '2026-12-16T12:00:00Z', actor: 'u1', actor_tier: 0,
          event: 'role.change', outcome: 'allowed', severity: 'warning', target_profile: 's1',
          scope: {}, reason: 'Owner said "quoted", and comma', request_id: 'req-17' }]);
      }
      if (table === 'activity_logs') {
        return query([{ id: 21, actor: 'u1', action: 'updated', table_name: 'profiles',
          record_id: 's1', details: { note: 'line, quote "x"' }, created_at: '2026-12-16T12:00:00Z' }]);
      }
      return from(table);
    };
    return client;
  };
})();
