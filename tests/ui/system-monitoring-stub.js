(function () {
  var original = window.supabase.createClient;

  function query(data, error) {
    var single = false;
    var proxy;
    proxy = new Proxy(function () {}, {
      get: function (_, key) {
        if (key === 'then') {
          return function (resolve, reject) {
            var value = single && Array.isArray(data) ? (data[0] || null) : data;
            return Promise.resolve({ data: value, error: error || null }).then(resolve, reject);
          };
        }
        if (key === 'single' || key === 'maybeSingle') return function () { single = true; return proxy; };
        return function () { return proxy; };
      },
      apply: function () { return proxy; }
    });
    return proxy;
  }

  window.supabase.createClient = function () {
    var client = original.apply(this, arguments);
    var from = client.from.bind(client);
    var rpc = client.rpc.bind(client);
    window.__MONITOR_RPC = window.__MONITOR_RPC || 0;
    client.from = function (table) {
      if (table === 'profiles') {
        return query(
          [{ id: 'u1', name: 'Owner', role: 'admin', email: 'owner@example.test' }],
          window.__MONITOR_FAILURE === 'profiles' ? { message: 'Simulated database denial' } : null
        );
      }
      if (table === 'gov_security_events') return query([]);
      return from(table);
    };
    client.rpc = function (name, args) {
      if (name === 'owner_health') {
        window.__MONITOR_RPC += 1;
        if (window.__MONITOR_FAILURE === 'owner_health') {
          return Promise.resolve({ data: null, error: { message: 'Simulated health-service denial' } });
        }
        return Promise.resolve({
          data: { people: { staff: 5 }, work: { active: 3, overdue: 1 }, as_of: '2026-12-16T12:00:00Z' },
          error: null
        });
      }
      return rpc(name, args);
    };
    return client;
  };
})();
