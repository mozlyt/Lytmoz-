// App 67 read-only sales reporting projection contract.
// This validates an already-authorised server projection; it does not fetch data or grant access.
const TOP = new Set(['schema_version','business_id','period_start','period_end','currency','generated_at','policy','rows']);
const POLICY = new Set(['id','version','included_order_states','excludes_customer_data']);
const ROW = new Set(['product_id','units_sold','gross_sales_minor','discounts_minor','refunds_minor','net_sales_minor','currency','as_of']);
const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;
const ISO_TIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?Z$/;
const CURRENCY = /^[A-Z]{3}$/;
function exactKeys(value, allowed, label) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new TypeError(label+' must be an object.');
  const extra=Object.keys(value).filter(k=>!allowed.has(k));
  if(extra.length) throw new TypeError(label+' contains unsupported fields: '+extra.join(', '));
}
function text(value,label) {
  if(typeof value!=='string'||!value.trim()) throw new TypeError(label+' is required.');
  return value;
}
function integer(value,label) {
  if(!Number.isSafeInteger(value)||value<0) throw new RangeError(label+' must be a non-negative safe integer.');
}
export function validateSalesProjection(input,{businessId,periodStart,periodEnd}={}) {
  exactKeys(input,TOP,'Projection');
  if(input.schema_version!=='1') throw new TypeError('Unsupported sales projection schema version.');
  text(input.business_id,'business_id');
  if(businessId && input.business_id!==businessId) throw new Error('Projection business scope does not match the selected business.');
  if(!ISO_DATE.test(input.period_start)||!ISO_DATE.test(input.period_end)||input.period_start>input.period_end) throw new TypeError('Projection period is invalid.');
  if(periodStart && input.period_start!==periodStart) throw new Error('Projection start date does not match the requested period.');
  if(periodEnd && input.period_end!==periodEnd) throw new Error('Projection end date does not match the requested period.');
  if(!CURRENCY.test(input.currency)) throw new TypeError('Projection currency must be an ISO 4217 code.');
  if(!ISO_TIME.test(input.generated_at)) throw new TypeError('generated_at must be a UTC timestamp.');
  exactKeys(input.policy,POLICY,'Policy');
  text(input.policy.id,'policy.id'); text(input.policy.version,'policy.version');
  if(!Array.isArray(input.policy.included_order_states)||!input.policy.included_order_states.length||input.policy.included_order_states.some(x=>typeof x!=='string'||!x.trim())) throw new TypeError('Policy must declare included order states.');
  if(input.policy.excludes_customer_data!==true) throw new Error('Projection must explicitly guarantee that customer data is excluded.');
  if(!Array.isArray(input.rows)) throw new TypeError('Projection rows must be an array.');
  const seen=new Set();
  for(const [i,row] of input.rows.entries()) {
    exactKeys(row,ROW,'Row '+i);
    text(row.product_id,'row.product_id');
    if(seen.has(row.product_id)) throw new Error('Projection must contain one aggregate row per product and period.');
    seen.add(row.product_id);
    integer(row.units_sold,'units_sold');
    for(const k of ['gross_sales_minor','discounts_minor','refunds_minor','net_sales_minor']) integer(row[k],k);
    if(row.currency!==input.currency) throw new Error('Row currency must match projection currency.');
    if(!ISO_TIME.test(row.as_of)) throw new TypeError('row.as_of must be a UTC timestamp.');
    if(row.gross_sales_minor-row.discounts_minor-row.refunds_minor!==row.net_sales_minor) throw new Error('Row net sales must reconcile to gross less discounts and refunds.');
  }
  return input;
}
