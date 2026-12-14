import test from 'node:test';
import assert from 'node:assert/strict';
import { contributionPerUnit, requiredUnits, requiredContribution, requiredPurchaseQuantity, staffingLadder, planProduct } from '../assets/profit-planner.mjs';

test('GH₵86 cost and GH₵172 price yield GH₵86 contribution and 233 units',()=>{
  assert.equal(contributionPerUnit(172,86),86);
  assert.equal(requiredUnits(20000,86),233);
  assert.deepEqual(planProduct({price:172,verifiedUnitCost:86,requiredContribution:20000}),{
    status:'conditional',contributionPerUnit:86,units:233,totalContribution:20038,surplus:38
  });
});
test('required contribution adds expenses and target without conflating them',()=>{
  assert.equal(requiredContribution(10000,10000),20000);
});
test('zero or negative contribution cannot produce a misleading unit target',()=>{
  assert.throws(()=>requiredUnits(1000,0),/positive contribution/);
  assert.equal(planProduct({price:80,verifiedUnitCost:86,requiredContribution:20000}).status,'not-feasible');
});
test('purchase quantity subtracts available and confirmed incoming stock',()=>{
  assert.equal(requiredPurchaseQuantity({plannedUnits:233,availableStock:20,confirmedIncoming:13}),200);
  assert.equal(requiredPurchaseQuantity({plannedUnits:20,availableStock:30}),0);
});
test('staffing ladder supports more than ten people and capacity assumptions',()=>{
  assert.equal(staffingLadder({requiredUnits:233,weeklyUnitsPerPerson:24}).find(x=>x.meetsTarget).people,3);
  assert.equal(staffingLadder({requiredUnits:233,weeklyUnitsPerPerson:30}).find(x=>x.meetsTarget).people,2);
  assert.ok(staffingLadder({requiredUnits:1200,weeklyUnitsPerPerson:24}).length>10);
});

test('staffing ladder rejects fractional capacity rounded below one unit',()=>{
  assert.throws(()=>staffingLadder({requiredUnits:1,weeklyUnitsPerPerson:0.1,weeks:1}),/capacity must be at least one/);
});
test('required contribution rejects unsafe integer totals',()=>{
  assert.throws(()=>requiredContribution(Number.MAX_SAFE_INTEGER/100,1),/safe precision/);
});
