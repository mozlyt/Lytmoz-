import test from 'node:test';
import assert from 'node:assert/strict';
import { calculatePosCart, calculateCashChange } from '../assets/pos-transaction.mjs';

const sample = () => ({
  currency: 'GHS',
  lines: [
    { productId: 'p1', name: 'Massage oil', quantity: 2, unitPriceMinor: 1250 },
    { productId: 'p2', name: 'Resistance band', quantity: 1, unitPriceMinor: 3500 }
  ],
  discountMinor: 500
});

test('calculates cart totals in integer minor units without floating point', () => {
  const result = calculatePosCart(sample());
  assert.equal(result.subtotalMinor, 6000);
  assert.equal(result.discountMinor, 500);
  assert.equal(result.totalMinor, 5500);
  assert.equal(result.currency, 'GHS');
});

test('keeps tax, stock and payment explicitly unverified and untouched', () => {
  const result = calculatePosCart(sample());
  assert.equal(result.taxMinor, null);
  assert.equal(result.taxStatus, 'not_calculated');
  assert.equal(result.inventoryStatus, 'not_checked');
  assert.equal(result.paymentStatus, 'not_taken');
});

test('calculates sufficient cash tender and change', () => {
  assert.deepEqual(calculateCashChange({ totalMinor: 5500, tenderedMinor: 6000 }), {
    sufficient: true, shortfallMinor: 0, changeMinor: 500
  });
});

test('reports a short payment without producing negative change', () => {
  assert.deepEqual(calculateCashChange({ totalMinor: 5500, tenderedMinor: 5000 }), {
    sufficient: false, shortfallMinor: 500, changeMinor: null
  });
});

test('rejects an empty cart and malformed currency', () => {
  assert.throws(() => calculatePosCart({ currency: 'GHS', lines: [] }), /At least one cart line/);
  assert.throws(() => calculatePosCart({ currency: 'ghs', lines: sample().lines }), /ISO currency/);
});

test('rejects duplicate product rows and invalid quantities', () => {
  const x = sample();
  x.lines.push({ ...x.lines[0] });
  assert.throws(() => calculatePosCart(x), /only once/);
  assert.throws(() => calculatePosCart({ currency: 'GHS', lines: [{ productId: 'p', name: 'x', quantity: 0, unitPriceMinor: 100 }] }), /quantity/);
});

test('rejects negative prices and discounts larger than subtotal', () => {
  assert.throws(() => calculatePosCart({ currency: 'GHS', lines: [{ productId: 'p', name: 'x', quantity: 1, unitPriceMinor: -1 }] }), /unitPriceMinor/);
  assert.throws(() => calculatePosCart({ ...sample(), discountMinor: 99999 }), /Discount cannot exceed/);
});

test('rejects fractional minor units and unsafe arithmetic', () => {
  assert.throws(() => calculatePosCart({ currency: 'GHS', lines: [{ productId: 'p', name: 'x', quantity: 1, unitPriceMinor: 1.5 }] }), /unitPriceMinor/);
  assert.throws(() => calculatePosCart({ currency: 'GHS', lines: [{ productId: 'p', name: 'x', quantity: 2, unitPriceMinor: Number.MAX_SAFE_INTEGER }] }), /line total/);
});

test('does not mutate caller-provided cart data', () => {
  const input = sample();
  const before = structuredClone(input);
  calculatePosCart(input);
  assert.deepEqual(input, before);
});
