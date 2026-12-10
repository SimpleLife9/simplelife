import assert from 'node:assert/strict';
import test from 'node:test';
import { reviewTrend } from './reviewTrend.js';

test('multiple observations on the same UTC date cannot establish a trend', () => {
  assert.equal(reviewTrend([
    { created_at: '2026-12-09T23:50:00-05:00', blocked_count: 4 },
    { created_at: '2026-12-10T15:00:00Z', blocked_count: 2 },
    { created_at: 'invalid', blocked_count: 5 },
  ]), null);
});

test('compares the last observation on the two latest distinct sample days', () => {
  assert.deepEqual(reviewTrend([
    { created_at: '2026-12-08T13:00:00Z', blocked_count: 4 },
    { created_at: '2026-12-10T10:00:00Z', blocked_count: 1 },
    { created_at: '2026-12-08T15:00:00Z', blocked_count: 3 },
  ]), { latest: '2026-12-10', previous: '2026-12-08', change: -2 });
});
