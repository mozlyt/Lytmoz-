const TOP=new Set(['schema_version','business_id','period_start','period_end','generated_at','policy','rows']);
const POLICY=new Set(['id','version','included_order_states','excludes_customer_data']);
const ROW=new Set(['product_id','units_sold','as_of']);
const DATE=/^\\d{4}-\\d{2}-\\d{2}$/;
const TIME=/^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(?:\\.\\d{1,3})?Z$/;
function object(value,keys,label){if(!value||typeof value!=='object'||Array.isArray(value))throw new TypeError(label+' must be an object.');const extra=Object.keys(value).filter(k=>!keys.has(k));if(extra.length)throw new TypeError(label+' contains unsupported fields: '+extra.join(', '));}
function requiredText(v,label){if(typeof v!=='string'||!v.trim())throw new TypeError(label+' is required.');}
function validDate(v){if(!DATE.test(v))return false;const d=new Date(v+'T00:00:00Z');return Number.isFinite(d.getTime())&&d.toISOString().slice(0,10)===v;}
function validTime(v){if(!TIME.test(v))return false;const d=new Date(v);const dot=v.indexOf('.');const normalized=dot<0?v.replace(/Z$/,'.000Z'):v.slice(0,dot+1)+v.slice(dot+1,-1).padEnd(3,'0')+'Z';return Number.isFinite(d.getTime())&&d.toISOString()===normalized;}
export function validateSalesQuantityProjection(input,{businessId,periodStart,periodEnd}={}){
 object(input,TOP,'Projection');
 if(input.schema_version!=='1')throw new TypeError('Unsupported sales quantity schema version.');
 requiredText(input.business_id,'business_id');
 if(businessId&&input.business_id!==businessId)throw new Error('Projection business scope does not match the selected business.');
 if(!validDate(input.period_start)||!validDate(input.period_end)||input.period_start>input.period_end)throw new TypeError('Projection period is invalid.');
 if(periodStart&&input.period_start!==periodStart)throw new Error('Projection start date does not match the requested period.');
 if(periodEnd&&input.period_end!==periodEnd)throw new Error('Projection end date does not match the requested period.');
 if(!validTime(input.generated_at))throw new TypeError('generated_at must be a UTC timestamp.');
 object(input.policy,POLICY,'Policy');
 requiredText(input.policy.id,'policy.id');requiredText(input.policy.version,'policy.version');
 if(!Array.isArray(input.policy.included_order_states)||!input.policy.included_order_states.length||input.policy.included_order_states.some(x=>typeof x!=='string'||!x.trim()))throw new TypeError('Policy must declare included order states.');
 if(input.policy.excludes_customer_data!==true)throw new Error('Projection must explicitly guarantee that customer data is excluded.');
 if(!Array.isArray(input.rows))throw new TypeError('Projection rows must be an array.');
 const seen=new Set();
 for(const [i,row] of input.rows.entries()){
  object(row,ROW,'Row '+i);requiredText(row.product_id,'row.product_id');
  if(seen.has(row.product_id))throw new Error('Projection must contain one aggregate row per product and period.');seen.add(row.product_id);
  if(typeof row.units_sold!=='number'||!Number.isFinite(row.units_sold)||row.units_sold<=0)throw new RangeError('units_sold must be a positive finite number.');
  if(!validTime(row.as_of))throw new TypeError('row.as_of must be a UTC timestamp.');
 }
 return input;
}
