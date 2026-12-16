// In-memory App 55 data for browser acceptance checks; database rules are covered separately.
(function () {
  var original = window.supabase.createClient;
  var rows = [], calls = [];
  function context() {
    return {
      me: 'u1',
      today: new Date().toISOString().slice(0, 10),
      can_view_team: true,
      can_manage: true,
      people: [{ id: 'u1', name: 'Owner' }, { id: 's1', name: 'Ama Mensah' }],
      shifts: [],
      records: rows.slice()
    };
  }
  window.__ATTENDANCE_RPC = calls;
  window.supabase.createClient = function () {
    var client = original.apply(this, arguments);
    var rpc = client.rpc.bind(client);
    client.rpc = function (name, args) {
      args = args || {};
      calls.push([name, args]);
      if (name === 'attendance_context') return Promise.resolve({ data: context(), error: null });
      if (name === 'attendance_punch') {
        var row = rows.filter(function (r) { return r.profile_id === 'u1' && r.work_date === context().today; })[0];
        if (args.kind_ === 'in') {
          if (!row) {
            row = { id: 1, profile_id: 'u1', person_name: 'Owner', work_date: context().today, status: 'present', break_minutes: 0, check_in_at: new Date().toISOString(), check_out_at: null };
            rows.push(row);
          }
        } else if (row) row.check_out_at = new Date().toISOString();
        return Promise.resolve({ data: { id: row && row.id }, error: null });
      }
      return rpc(name, args);
    };
    return client;
  };
})();
