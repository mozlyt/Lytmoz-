import test from 'node:test';
import assert from 'node:assert/strict';
import {
  validateSubscriptionPlan,
  createSubscription,
  markSubscriptionPastDue,
  cancelSubscription,
  advanceSubscriptionPeriod
} from '../assets/subscriptions-core.mjs';

const plan = () => ({
  planId: 'monthly-care',
  name: 'Monthly Care',
  currency: 'GHS',
  amountMinor: 12500,
  interval: 'month',
  intervalCount: 1
});
const subscription = (overrides = {}) => createSubscription({
  subscriptionId: 'sub-001',
  customerId: 'customer-001',
  plan: plan(),
  startDate: '2026-01-31',
  ...overrides
});

test('validates and normalizes a recurring plan without mutating input', () => {
  const input = plan();
  const before = structuredClone(input);
  const result = validateSubscriptionPlan(input);
  assert.equal(result.interval, 'month');
  assert.equal(result.intervalCount, 1);
  assert.deepEqual(input, before);
});

test('rejects invalid currency, interval and unsafe minor-unit amounts', () => {
  assert.throws(() => validateSubscriptionPlan({ ...plan(), currency: 'ghs' }), /ISO currency/);
  assert.throws(() => validateSubscriptionPlan({ ...plan(), interval: 'fortnight' }), /interval/);
  assert.throws(() => validateSubscriptionPlan({ ...plan(), amountMinor: 1.2 }), /safe integer/);
});

test('creates an active monthly subscription with month-end clamping', () => {
  const result = subscription();
  assert.equal(result.status, 'active');
  assert.equal(result.currentPeriodStart, '2026-01-31');
  assert.equal(result.currentPeriodEnd, '2026-02-28');
  assert.equal(result.paymentStatus, 'not_processed');
  assert.equal(result.persistenceStatus, 'not_saved');
});

test('creates a trial then schedules the paid period after the trial', () => {
  const result = subscription({ startDate: '2026-03-01', trialDays: 14 });
  assert.equal(result.status, 'trialing');
  assert.equal(result.trialEnd, '2026-03-15');
  assert.equal(result.currentPeriodStart, '2026-03-15');
  assert.equal(result.currentPeriodEnd, '2026-04-15');
});

test('rejects inactive plans, invalid dates and zero interval count', () => {
  assert.throws(() => subscription({ plan: { ...plan(), active: false } }), /inactive plan/);
  assert.throws(() => subscription({ startDate: '2026-02-30' }), /real calendar date/);
  assert.throws(() => validateSubscriptionPlan({ ...plan(), intervalCount: 0 }), /intervalCount/);
});

test('marks an active subscription past due without pretending to collect payment', () => {
  const result = markSubscriptionPastDue(subscription());
  assert.equal(result.status, 'past_due');
  assert.equal(result.paymentStatus, 'action_required');
});

test('renews the schedule while leaving payment unprocessed', () => {
  const result = advanceSubscriptionPeriod(subscription());
  assert.equal(result.currentPeriodStart, '2026-02-28');
  assert.equal(result.currentPeriodEnd, '2026-03-28');
  assert.equal(result.paymentStatus, 'not_processed');
});

test('supports cancellation at period end and immediate cancellation', () => {
  const current = subscription();
  const scheduled = cancelSubscription(current);
  assert.equal(scheduled.cancelAtPeriodEnd, true);
  const ended = advanceSubscriptionPeriod(scheduled);
  assert.equal(ended.status, 'canceled');
  assert.equal(ended.canceledAt, '2026-02-28');
  const immediate = cancelSubscription(current, { atPeriodEnd: false, canceledAt: '2026-02-10' });
  assert.equal(immediate.status, 'canceled');
  assert.equal(immediate.canceledAt, '2026-02-10');
});

test('rejects invalid lifecycle transitions and does not mutate source records', () => {
  const current = subscription();
  const before = structuredClone(current);
  assert.throws(() => markSubscriptionPastDue({ ...current, status: 'canceled' }), /Only active or trialing/);
  assert.throws(() => advanceSubscriptionPeriod({ ...current, status: 'paused' }), /Only active/);
  assert.deepEqual(current, before);
});

test('supports annual and weekly billing boundaries', () => {
  const annual = subscription({ startDate: '2024-02-29', plan: { ...plan(), interval: 'year' } });
  assert.equal(annual.currentPeriodEnd, '2025-02-28');
  const weekly = subscription({ startDate: '2026-01-01', plan: { ...plan(), interval: 'week' } });
  assert.equal(weekly.currentPeriodEnd, '2026-01-08');
});
