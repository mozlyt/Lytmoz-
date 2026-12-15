// App 21 Subscriptions — pure lifecycle and billing-schedule foundation.
// This module does not charge customers, collect payment details, invoice, or persist records.

const INTERVALS = new Set(['day', 'week', 'month', 'year']);
const STATUSES = new Set(['trialing', 'active', 'past_due', 'paused', 'canceled', 'expired']);

function requiredText(value, label) {
  if (typeof value !== 'string' || !value.trim()) throw new TypeError(label + ' is required.');
  return value.trim();
}
function safeInteger(value, label, min = 0) {
  if (!Number.isSafeInteger(value) || value < min) throw new RangeError(label + ' must be a safe integer of at least ' + min + '.');
  return value;
}
function isoDate(value, label) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) throw new TypeError(label + ' must use YYYY-MM-DD.');
  const date = new Date(value + 'T00:00:00.000Z');
  if (!Number.isFinite(date.getTime()) || date.toISOString().slice(0, 10) !== value) throw new RangeError(label + ' must be a real calendar date.');
  return date;
}
function formatDate(date) { return date.toISOString().slice(0, 10); }
function addMonthsClamped(date, months) {
  const day = date.getUTCDate();
  const target = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + months, 1));
  const lastDay = new Date(Date.UTC(target.getUTCFullYear(), target.getUTCMonth() + 1, 0)).getUTCDate();
  target.setUTCDate(Math.min(day, lastDay));
  return target;
}
function addPeriod(date, interval, count) {
  if (interval === 'day') return new Date(date.getTime() + count * 86400000);
  if (interval === 'week') return new Date(date.getTime() + count * 7 * 86400000);
  if (interval === 'month') return addMonthsClamped(date, count);
  if (interval === 'year') return addMonthsClamped(date, count * 12);
  throw new TypeError('Unsupported billing interval.');
}

export function validateSubscriptionPlan(plan) {
  if (!plan || typeof plan !== 'object' || Array.isArray(plan)) throw new TypeError('plan is required.');
  const normalized = {
    planId: requiredText(plan.planId, 'planId'),
    name: requiredText(plan.name, 'name'),
    currency: requiredText(plan.currency, 'currency'),
    amountMinor: safeInteger(plan.amountMinor, 'amountMinor'),
    interval: requiredText(plan.interval, 'interval'),
    intervalCount: safeInteger(plan.intervalCount ?? 1, 'intervalCount', 1),
    active: plan.active !== false
  };
  if (!/^[A-Z]{3}$/.test(normalized.currency)) throw new TypeError('currency must be a three-letter uppercase ISO currency code.');
  if (!INTERVALS.has(normalized.interval)) throw new TypeError('interval must be day, week, month or year.');
  return Object.freeze(normalized);
}

export function createSubscription({ subscriptionId, customerId, plan, startDate, trialDays = 0 }) {
  const normalizedPlan = validateSubscriptionPlan(plan);
  const id = requiredText(subscriptionId, 'subscriptionId');
  const customer = requiredText(customerId, 'customerId');
  const start = isoDate(startDate, 'startDate');
  safeInteger(trialDays, 'trialDays');
  if (!normalizedPlan.active) throw new Error('An inactive plan cannot start a subscription.');
  const trialEnd = new Date(start.getTime() + trialDays * 86400000);
  const isTrialing = trialDays > 0;
  const periodStart = isTrialing ? trialEnd : start;
  const periodEnd = addPeriod(periodStart, normalizedPlan.interval, normalizedPlan.intervalCount);
  return Object.freeze({
    subscriptionId: id,
    customerId: customer,
    plan: normalizedPlan,
    status: isTrialing ? 'trialing' : 'active',
    trialStart: isTrialing ? formatDate(start) : null,
    trialEnd: isTrialing ? formatDate(trialEnd) : null,
    currentPeriodStart: formatDate(periodStart),
    currentPeriodEnd: formatDate(periodEnd),
    cancelAtPeriodEnd: false,
    canceledAt: null,
    paymentStatus: 'not_processed',
    persistenceStatus: 'not_saved'
  });
}

export function markSubscriptionPastDue(subscription) {
  if (!subscription || !['active', 'trialing'].includes(subscription.status)) {
    throw new Error('Only active or trialing subscriptions can become past_due.');
  }
  return Object.freeze({ ...subscription, status: 'past_due', paymentStatus: 'action_required' });
}

export function cancelSubscription(subscription, { atPeriodEnd = true, canceledAt } = {}) {
  if (!subscription || !STATUSES.has(subscription.status)) throw new TypeError('A valid subscription is required.');
  if (subscription.status === 'canceled' || subscription.status === 'expired') throw new Error('Subscription is already ended.');
  if (atPeriodEnd) return Object.freeze({ ...subscription, cancelAtPeriodEnd: true });
  const date = isoDate(canceledAt, 'canceledAt');
  return Object.freeze({
    ...subscription,
    status: 'canceled',
    cancelAtPeriodEnd: false,
    canceledAt: formatDate(date)
  });
}

// Advances only the schedule. It does not attempt collection or assert that payment succeeded.
export function advanceSubscriptionPeriod(subscription) {
  if (!subscription || !['active', 'trialing', 'past_due'].includes(subscription.status)) {
    throw new Error('Only active, trialing or past_due subscriptions can advance.');
  }
  const end = isoDate(subscription.currentPeriodEnd, 'currentPeriodEnd');
  if (subscription.cancelAtPeriodEnd) {
    return Object.freeze({
      ...subscription,
      status: 'canceled',
      cancelAtPeriodEnd: false,
      canceledAt: formatDate(end)
    });
  }
  const start = end;
  const nextEnd = addPeriod(start, subscription.plan.interval, subscription.plan.intervalCount);
  return Object.freeze({
    ...subscription,
    status: subscription.status === 'trialing' ? 'active' : subscription.status,
    currentPeriodStart: formatDate(start),
    currentPeriodEnd: formatDate(nextEnd),
    paymentStatus: 'not_processed'
  });
}
