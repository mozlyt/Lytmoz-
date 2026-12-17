import test from "node:test";
import assert from "node:assert/strict";
import {
  calculateHourlyLabourRate,
  calculateTaskLabourCost,
  calculateOverheadRate,
  calculateServiceCost,
  calculatePriceFromContribution,
  calculatePriceFromMargin,
  comparePublicPrice,
} from "../assets/service-costing.mjs";

test("monthly planning compensation converts using editable productive hours", () => {
  assert.equal(calculateHourlyLabourRate(9750, 120), 81.25);
  assert.equal(calculateHourlyLabourRate(10500, 120), 87.5);
});

test("task labour cost uses pesewa precision", () => {
  assert.equal(calculateTaskLabourCost({ hours: 2.5, hourlyRate: 81.25 }), 203.13);
});

test("overhead rate is based on the explicit productive-hour denominator", () => {
  assert.equal(calculateOverheadRate({ monthlyOverhead: 1200, productiveDeliveryHours: 120 }), 10);
});

test("service cost keeps labour, direct expenses and overhead separate", () => {
  assert.deepEqual(calculateServiceCost({
    labourCosts: [203.13, 75],
    directExpenses: [40.25],
    overheadCost: 10,
  }), {
    labourCost: 278.13,
    directExpenses: 40.25,
    overheadCost: 10,
    totalDeliveryCost: 328.38,
  });
});

test("price from required contribution is cost plus contribution", () => {
  assert.equal(calculatePriceFromContribution({ deliveryCost: 328.38, requiredContribution: 100 }), 428.38);
});

test("price from target margin uses margin rather than markup", () => {
  assert.equal(calculatePriceFromMargin({ deliveryCost: 300, targetMarginPercent: 25 }), 400);
});

test("public reference below calculated floor is flagged", () => {
  assert.equal(comparePublicPrice({ calculatedPriceFloor: 600, publicReferencePrice: 550 }).belowCostFloor, true);
  assert.equal(comparePublicPrice({ calculatedPriceFloor: 600, publicReferencePrice: 650 }).belowCostFloor, false);
});

test("invalid or incomplete assumptions fail rather than silently becoming zero", () => {
  assert.throws(() => calculateHourlyLabourRate(5000, 0), /greater than zero/);
  assert.throws(() => calculatePriceFromMargin({ deliveryCost: 300, targetMarginPercent: 100 }), /less than 100/);
  assert.throws(() => calculateServiceCost({ labourCosts: null, directExpenses: [], overheadCost: 0 }), /must be arrays/);
});
