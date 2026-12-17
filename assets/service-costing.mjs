/**
 * Lytmoz App 67 — Service Costing Engine
 * Pure calculation functions. Money is represented in integer minor units
 * (pesewas for GHS) to avoid floating-point currency drift.
 *
 * This module contains no rate card, employee data, storage, or network access.
 */

const assertFinite = (value, name) => {
  if (!Number.isFinite(value)) throw new TypeError(`${name} must be a finite number`);
};

export function toMinorUnits(amount) {
  assertFinite(amount, "amount");
  return Math.round(amount * 100);
}

export function fromMinorUnits(minorUnits) {
  if (!Number.isSafeInteger(minorUnits)) throw new TypeError("minorUnits must be a safe integer");
  return minorUnits / 100;
}

export function calculateHourlyLabourRate(monthlyCost, productiveHours) {
  assertFinite(monthlyCost, "monthlyCost");
  assertFinite(productiveHours, "productiveHours");
  if (monthlyCost < 0) throw new RangeError("monthlyCost cannot be negative");
  if (productiveHours <= 0) throw new RangeError("productiveHours must be greater than zero");
  return fromMinorUnits(Math.ceil(toMinorUnits(monthlyCost) / productiveHours));
}

export function calculateTaskLabourCost({ hours, hourlyRate }) {
  assertFinite(hours, "hours");
  assertFinite(hourlyRate, "hourlyRate");
  if (hours < 0 || hourlyRate < 0) throw new RangeError("hours and hourlyRate cannot be negative");
  return fromMinorUnits(Math.ceil(toMinorUnits(hourlyRate) * hours));
}

export function calculateOverheadRate({ monthlyOverhead, productiveDeliveryHours }) {
  assertFinite(monthlyOverhead, "monthlyOverhead");
  assertFinite(productiveDeliveryHours, "productiveDeliveryHours");
  if (monthlyOverhead < 0) throw new RangeError("monthlyOverhead cannot be negative");
  if (productiveDeliveryHours <= 0) throw new RangeError("productiveDeliveryHours must be greater than zero");
  return fromMinorUnits(Math.ceil(toMinorUnits(monthlyOverhead) / productiveDeliveryHours));
}

export function calculateServiceCost({
  labourCosts,
  directExpenses,
  overheadCost,
}) {
  if (!Array.isArray(labourCosts) || !Array.isArray(directExpenses)) {
    throw new TypeError("labourCosts and directExpenses must be arrays");
  }
  assertFinite(overheadCost, "overheadCost");
  if (overheadCost < 0) throw new RangeError("overheadCost cannot be negative");

  const labour = labourCosts.reduce((sum, item) => {
    assertFinite(item, "labour cost item");
    if (item < 0) throw new RangeError("labour cost items cannot be negative");
    return sum + toMinorUnits(item);
  }, 0);

  const direct = directExpenses.reduce((sum, item) => {
    assertFinite(item, "direct expense item");
    if (item < 0) throw new RangeError("direct expense items cannot be negative");
    return sum + toMinorUnits(item);
  }, 0);

  const overhead = toMinorUnits(overheadCost);
  const totalMinor = labour + direct + overhead;
  if (!Number.isSafeInteger(totalMinor)) throw new RangeError("total cost exceeds safe currency precision");

  return {
    labourCost: fromMinorUnits(labour),
    directExpenses: fromMinorUnits(direct),
    overheadCost: fromMinorUnits(overhead),
    totalDeliveryCost: fromMinorUnits(totalMinor),
  };
}

export function calculatePriceFromContribution({ deliveryCost, requiredContribution }) {
  assertFinite(deliveryCost, "deliveryCost");
  assertFinite(requiredContribution, "requiredContribution");
  if (deliveryCost < 0 || requiredContribution < 0) {
    throw new RangeError("deliveryCost and requiredContribution cannot be negative");
  }
  const priceMinor = toMinorUnits(deliveryCost) + toMinorUnits(requiredContribution);
  return fromMinorUnits(priceMinor);
}

export function calculatePriceFromMargin({ deliveryCost, targetMarginPercent }) {
  assertFinite(deliveryCost, "deliveryCost");
  assertFinite(targetMarginPercent, "targetMarginPercent");
  if (deliveryCost < 0) throw new RangeError("deliveryCost cannot be negative");
  if (targetMarginPercent < 0 || targetMarginPercent >= 100) {
    throw new RangeError("targetMarginPercent must be at least 0 and less than 100");
  }
  const costMinor = toMinorUnits(deliveryCost);
  return fromMinorUnits(Math.ceil(costMinor / (1 - targetMarginPercent / 100)));
}

export function comparePublicPrice({ calculatedPriceFloor, publicReferencePrice }) {
  assertFinite(calculatedPriceFloor, "calculatedPriceFloor");
  assertFinite(publicReferencePrice, "publicReferencePrice");
  if (calculatedPriceFloor < 0 || publicReferencePrice < 0) {
    throw new RangeError("prices cannot be negative");
  }
  const floor = toMinorUnits(calculatedPriceFloor);
  const reference = toMinorUnits(publicReferencePrice);
  return {
    belowCostFloor: reference < floor,
    difference: fromMinorUnits(reference - floor),
    calculatedPriceFloor: fromMinorUnits(floor),
    publicReferencePrice: fromMinorUnits(reference),
  };
}
