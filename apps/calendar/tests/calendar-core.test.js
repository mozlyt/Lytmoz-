const test = require('node:test');
const assert = require('node:assert/strict');
const calendar = require('../apps/calendar/calendar-app.js');

test('dateKey produces stable local calendar keys', () => {
  assert.equal(calendar.dateKey(new Date(2026, 11, 14, 15, 30)), '2026-12-14');
});

test('monthStart returns the first day without changing the input', () => {
  const input = new Date(2026, 11, 14, 15, 30);
  const start = calendar.monthStart(input);
  assert.equal(calendar.dateKey(start), '2026-12-01');
  assert.equal(input.getDate(), 14);
});

test('sameDay compares calendar days, not clock times', () => {
  assert.equal(calendar.sameDay(new Date(2026, 11, 14, 8), new Date(2026, 11, 14, 22)), true);
  assert.equal(calendar.sameDay(new Date(2026, 11, 14), new Date(2026, 11, 15)), false);
});

test('startOfWeek returns Sunday at local midnight', () => {
  const result = calendar.startOfWeek(new Date(2026, 11, 16, 18));
  assert.equal(result.getDay(), 0);
  assert.equal(result.getHours(), 0);
  assert.equal(calendar.dateKey(result), '2026-12-13');
});
