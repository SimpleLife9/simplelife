import test from 'node:test';
import assert from 'node:assert/strict';
import { canSpaceAction, nextRequestState, validIanaTimeZone } from './permissions.js';

test('space roles are private by default and object deny wins over role defaults', () => {
  assert.equal(canSpaceAction('viewer', 'view'), true);
  assert.equal(canSpaceAction('viewer', 'edit'), false);
  assert.equal(canSpaceAction('member', 'comment'), true);
  assert.equal(canSpaceAction('member', 'create'), false);
  assert.equal(canSpaceAction('editor', 'edit', [{ action: 'edit', effect: 'deny' }]), false);
  assert.equal(canSpaceAction('member', 'edit', [{ action: 'edit', effect: 'allow' }]), true);
  assert.equal(canSpaceAction('unknown', 'view'), false);
});

test('request decisions are explicit and only the current recipient can respond', () => {
  assert.equal(nextRequestState('requested', 'accept', true), 'accepted');
  assert.equal(nextRequestState('requested', 'counterpropose', true), 'counterproposed');
  assert.throws(() => nextRequestState('requested', 'accept', false), /Only the person/);
  assert.throws(() => nextRequestState('accepted', 'accept', true), /already resolved/);
});

test('time zone values are validated against the runtime IANA database', () => {
  assert.equal(validIanaTimeZone('America/New_York'), true);
  assert.equal(validIanaTimeZone('Not/AZone'), false);
});
