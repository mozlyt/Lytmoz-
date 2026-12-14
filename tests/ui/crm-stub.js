// Deterministic CRM RPC stub for the HQ browser test. No live Supabase requests or writes.
(function () {
  var rows = [
    { lead_id:101, name:'Ama Bakery', whatsapp:'0241234567', website:'amabakery.example', message:'Needs an ecommerce website and product catalogue.', created_at:new Date().toISOString(), legacy_status:'new', stage:'new_prospect', source:'website', assigned_to:null, assigned_name:null, next_action:null, next_action_at:null, qualification_note:null, lost_reason:null, updated_at:new Date().toISOString() },
    { lead_id:102, name:'Kofi Logistics', whatsapp:'0205550101', website:'', message:'Asked for a delivery management platform.', created_at:new Date(Date.now()-86400000).toISOString(), legacy_status:'contacted', stage:'contacted', source:'referral', assigned_to:'s2', assigned_name:'Kofi Boateng', next_action:'Call to understand fleet size', next_action_at:new Date(Date.now()+86400000).toISOString(), qualification_note:'Initial response received.', lost_reason:null, updated_at:new Date().toISOString() }
  ];
  var activities = {};
  window.__CRM_ROWS = rows; window.__CRM_RPC = [];
  var create = window.supabase.createClient;
  window.supabase.createClient = function () {
    var client = create.apply(this, arguments), base = client.rpc.bind(client);
    client.rpc = function (name, args) {
      args = args || {}; window.__CRM_RPC.push([name, args]);
      if (name === 'crm_leads_list') return Promise.resolve({ data: rows.map(function (r) { return Object.assign({}, r); }), error:null });
      if (name === 'crm_lead_update') {
        if (args.stage_ === 'lost' && !String(args.lost_reason_ || '').trim()) return Promise.resolve({ data:null, error:{ message:'Record why this lead was lost.' } });
        var row = rows.filter(function (r) { return r.lead_id === args.lead_id_; })[0];
        if (!row) return Promise.resolve({ data:null, error:{ message:'Lead not found.' } });
        row.stage=args.stage_; row.source=args.source_; row.assigned_to=args.assigned_to_;
        row.assigned_name=args.assigned_to_==='u1'?'Mensah Augustus':args.assigned_to_?row.assigned_name:null;
        row.next_action=args.next_action_; row.next_action_at=args.next_action_at_;
        row.qualification_note=args.qualification_note_; row.lost_reason=args.lost_reason_;
        return Promise.resolve({ data:null,error:null });
      }
      if (name === 'crm_lead_note') {
        var id=args.lead_id_, list=activities[id]||(activities[id]=[]);
        list.unshift({activity_id:list.length+1,activity_type:'note',body:args.note_,actor_name:'Mensah Augustus',created_at:new Date().toISOString()});
        return Promise.resolve({data:list[0].activity_id,error:null});
      }
      if (name === 'crm_lead_notes') return Promise.resolve({data:activities[args.lead_id_]||[],error:null});
      return base(name,args);
    };
    return client;
  };
})();
