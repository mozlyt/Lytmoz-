// App 20 POS — deterministic, side-effect-free transaction arithmetic.
// Amounts are integer minor units (e.g. pesewas for GHS). This module never charges,
// records, deducts stock, issues receipts or persists a transaction.
const CURRENCY = /^[A-Z]{3}$/;
const MAX = Number.MAX_SAFE_INTEGER;

function integer(value, label, { min = 0 } = {}) {
  if (!Number.isSafeInteger(value) || value < min) {
    throw new RangeError(label + ' must be a safe integer of at least ' + min + '.');
  }
  return value;
}
function text(value, label) {
  if (typeof value !== 'string' || !value.trim()) throw new TypeError(label + ' is required.');
  return value.trim();
}
function add(a, b, label) {
  const n = a + b;
  if (!Number.isSafeInteger(n) || n > MAX) throw new RangeError(label + ' exceeds the safe money range.');
  return n;
}

export function calculatePosCart({ currency, lines, discountMinor = 0 }) {
  if (typeof currency !== 'string' || !CURRENCY.test(currency)) {
    throw new TypeError('currency must be a three-letter uppercase ISO currency code.');
  }
  if (!Array.isArray(lines) || lines.length === 0) throw new TypeError('At least one cart line is required.');
  integer(discountMinor, 'discountMinor');
  const seen = new Set();
  const normalized = lines.map((line, index) => {
    if (!line || typeof line !== 'object' || Array.isArray(line)) throw new TypeError('Line ' + index + ' must be an object.');
    const id = text(line.productId, 'productId');
    const name = text(line.name, 'name');
    if (seen.has(id)) throw new Error('Each product may appear only once; combine its quantity into one line.');
    seen.add(id);
    const quantity = integer(line.quantity, 'quantity', { min: 1 });
    const unitPriceMinor = integer(line.unitPriceMinor, 'unitPriceMinor');
    const lineTotalMinor = unitPriceMinor * quantity;
    integer(lineTotalMinor, 'line total');
    return Object.freeze({ productId: id, name, quantity, unitPriceMinor, lineTotalMinor });
  });
  const subtotalMinor = normalized.reduce((sum, line) => add(sum, line.lineTotalMinor, 'Subtotal'), 0);
  if (discountMinor > subtotalMinor) throw new RangeError('Discount cannot exceed the cart subtotal.');
  const totalMinor = subtotalMinor - discountMinor;
  return Object.freeze({
    currency,
    lines: Object.freeze(normalized),
    subtotalMinor,
    discountMinor,
    taxMinor: null,
    totalMinor,
    taxStatus: 'not_calculated',
    inventoryStatus: 'not_checked',
    paymentStatus: 'not_taken'
  });
}

export function calculateCashChange({ totalMinor, tenderedMinor }) {
  integer(totalMinor, 'totalMinor');
  integer(tenderedMinor, 'tenderedMinor');
  if (tenderedMinor < totalMinor) {
    return Object.freeze({ sufficient: false, shortfallMinor: totalMinor - tenderedMinor, changeMinor: null });
  }
  return Object.freeze({ sufficient: true, shortfallMinor: 0, changeMinor: tenderedMinor - totalMinor });
}
