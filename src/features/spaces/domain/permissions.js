export const SPACE_ROLES = Object.freeze(['owner', 'admin', 'editor', 'member', 'viewer']);

const ROLE_ACTIONS = Object.freeze({
  owner: new Set(['view', 'create', 'edit', 'assign', 'comment', 'respond', 'complete', 'administer']),
  admin: new Set(['view', 'create', 'edit', 'assign', 'comment', 'respond', 'complete', 'administer']),
  editor: new Set(['view', 'create', 'edit', 'assign', 'comment', 'respond', 'complete']),
  member: new Set(['view', 'comment', 'respond', 'complete']),
  viewer: new Set(['view']),
});

export function canSpaceAction(role, action, acl = []) {
  if (!ROLE_ACTIONS[role]) return false;
  if (role === 'owner') return true;
  const override = acl.find((entry) => entry.action === action);
  if (override?.effect === 'deny') return false;
  if (override?.effect === 'allow') return true;
  return ROLE_ACTIONS[role].has(action);
}

export function nextRequestState(current, decision, actorIsPendingRecipient) {
  if (!actorIsPendingRecipient) throw new Error('Only the person asked to respond can decide this request.');
  if (!['requested', 'counterproposed'].includes(current)) throw new Error('This request is already resolved.');
  if (decision === 'accept') return 'accepted';
  if (decision === 'reject') return 'rejected';
  if (decision === 'counterpropose') return 'counterproposed';
  throw new Error('Unknown request decision.');
}

export function validIanaTimeZone(value) {
  if (typeof value !== 'string' || !value.trim()) return false;
  try {
    new Intl.DateTimeFormat('en', { timeZone: value }).format(0);
    return true;
  } catch {
    return false;
  }
}
