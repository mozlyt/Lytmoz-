// Deterministic App 67 product-planning calculations. Currency is integer pesewas.
const cents = (v) => {
  if (!Number.isFinite(v) || v < 0) throw new RangeError('Money values must be finite and non-negative.');
  return Math.round(v * 100);
};
const amount = (v) => {
  if (!Number.isSafeInteger(v)) throw new RangeError('Money total exceeds safe precision.');
  return v / 100;
};
export function contributionPerUnit(price, verifiedUnitCost) {
  const p=cents(price), c=cents(verifiedUnitCost);
  return amount(p-c);
}
export function requiredUnits(requiredContribution, contribution) {
  const target=cents(requiredContribution), unit=cents(contribution);
  if(unit<=0) throw new RangeError('A product must have positive contribution before units can be calculated.');
  return Math.ceil(target/unit);
}
export function requiredContribution(monthlyExpenses, targetProfit) {
  const total=cents(monthlyExpenses)+cents(targetProfit);
  if(!Number.isSafeInteger(total)) throw new RangeError('Money total exceeds safe precision.');
  return amount(total);
}
export function requiredPurchaseQuantity({plannedUnits, availableStock, confirmedIncoming=0, approvedSafetyStock=0}) {
  for(const [k,v] of Object.entries({plannedUnits,availableStock,confirmedIncoming,approvedSafetyStock})) {
    if(!Number.isSafeInteger(v)||v<0) throw new RangeError(k+' must be a non-negative whole number.');
  }
  return Math.max(0,plannedUnits+approvedSafetyStock-availableStock-confirmedIncoming);
}
export function staffingLadder({requiredUnits:units, weeklyUnitsPerPerson, workingDays=20, weeks=4, maxUtilisation=1}) {
  if(!Number.isSafeInteger(units)||units<0) throw new RangeError('requiredUnits must be a non-negative whole number.');
  if(!Number.isFinite(weeklyUnitsPerPerson)||weeklyUnitsPerPerson<=0) throw new RangeError('weeklyUnitsPerPerson must be positive.');
  if(!Number.isFinite(workingDays)||workingDays<=0||!Number.isFinite(weeks)||weeks<=0) throw new RangeError('Calendar capacity must be positive.');
  if(!Number.isFinite(maxUtilisation)||maxUtilisation<=0||maxUtilisation>1) throw new RangeError('maxUtilisation must be in (0, 1].');
  const perPerson=Math.floor(weeklyUnitsPerPerson*weeks*maxUtilisation);
  if(units>0 && perPerson<1) throw new RangeError('Per-person period capacity must be at least one unit.');
  const needed=units===0?0:Math.ceil(units/perPerson);
  const count=Math.max(10,needed);
  return Array.from({length:count},(_,i)=>{
    const people=i+1, capacity=Math.floor(people*weeklyUnitsPerPerson*weeks*maxUtilisation);
    return {people,capacity,dailyTarget:units/workingDays,utilisation:capacity?units/capacity:0,meetsTarget:capacity>=units};
  });
}
export function planProduct({price,verifiedUnitCost,requiredContribution:target}) {
  const unit=contributionPerUnit(price,verifiedUnitCost);
  if(unit<=0) return {status:'not-feasible',contributionPerUnit:unit,units:null};
  const units=requiredUnits(target,unit);
  return {status:'conditional',contributionPerUnit:unit,units,totalContribution:amount(cents(unit)*units),surplus:amount(cents(unit)*units-cents(target))};
}
