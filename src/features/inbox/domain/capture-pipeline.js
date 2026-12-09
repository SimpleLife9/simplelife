export const INBOX_CATEGORIES = Object.freeze([
  'task',
  'event',
  'request',
  'habit',
  'goal_subgoal',
  'project',
  'note_idea',
  'list',
]);

const CAPTURE_INPUT_TYPES = new Set(['text', 'voice', 'file', 'import']);
const CATEGORY_SET = new Set(INBOX_CATEGORIES);

function assert(condition, message) {
  if (!condition) throw new RangeError(message);
}

function assertObject(value, label) {
  assert(value !== null && typeof value === 'object' && !Array.isArray(value),
    label + ' must be an object.');
}

/**
 * Builds the persistence payload without normalizing or rewriting the source.
 * The database owns timestamps and the authenticated writer derives owner IDs.
 */
export function createCaptureRecordDraft({ inputType, contentOriginal } = {}) {
  assert(CAPTURE_INPUT_TYPES.has(inputType), 'Unsupported capture input type.');
  assert(typeof contentOriginal === 'string', 'Original capture content must be a string.');
  assert(contentOriginal.trim().length > 0, 'Original capture content cannot be blank.');

  return Object.freeze({
    input_type: inputType,
    content_original: contentOriginal,
  });
}

/**
 * Allows only one in-flight submit from a mounted capture composer.
 * A second click while the first write is pending is ignored; the gate resets
 * after either success or failure so the user can retry intentionally.
 */
export function createSingleSubmissionGate() {
  let inFlight = false;

  return async function runOnce(operation) {
    assert(typeof operation === 'function', 'Submission operation must be a function.');
    if (inFlight) return false;

    inFlight = true;
    try {
      return await operation();
    } finally {
      inFlight = false;
    }
  };
}

/**
 * Validates an untrusted classification/splitting result.
 *
 * Offsets are JavaScript UTF-16 code-unit offsets. Fragments are reconstructed
 * from the original source; a caller-supplied fragment is accepted only when
 * it matches the exact source slice. Every character, including separators,
 * must belong to exactly one part.
 *
 * These are proposals only. Every returned part remains unreviewed and no
 * destination link or destination write is created by this function.
 */
export function validateCapturePartProposals(contentOriginal, proposals) {
  assert(typeof contentOriginal === 'string' && contentOriginal.trim().length > 0,
    'Original capture content cannot be blank.');
  assert(Array.isArray(proposals) && proposals.length > 0,
    'At least one capture-part proposal is required.');

  let cursor = 0;

  const validated = proposals.map((proposal, index) => {
    assertObject(proposal, 'Capture-part proposal');
    const { startOffset, endOffset, category, confidence, interpretation, requiresClarification } = proposal;

    assert(Number.isSafeInteger(startOffset) && Number.isSafeInteger(endOffset),
      'Capture-part offsets must be safe integers.');
    assert(startOffset === cursor,
      'Capture-part proposals must be contiguous, ordered and non-overlapping.');
    assert(endOffset > startOffset && endOffset <= contentOriginal.length,
      'Capture-part endOffset must follow startOffset and stay inside the original capture.');

    const originalFragment = contentOriginal.slice(startOffset, endOffset);
    assert(originalFragment.trim().length > 0,
      'Capture parts cannot consist only of whitespace.');
    if (proposal.originalFragment !== undefined) {
      assert(proposal.originalFragment === originalFragment,
        'Capture-part fragment must exactly match the original source range.');
    }

    assert(CATEGORY_SET.has(category), 'Capture-part category is not supported.');
    assert(typeof confidence === 'number' && Number.isFinite(confidence)
      && confidence >= 0 && confidence <= 1,
    'Capture-part confidence must be a finite number between 0 and 1.');
    assert(typeof requiresClarification === 'boolean',
      'Capture-part proposal must explicitly state whether clarification is required.');
    assert(interpretation == null || typeof interpretation === 'string',
      'Capture-part interpretation must be plain text.');

    cursor = endOffset;

    return Object.freeze({
      part: Object.freeze({
        part_index: index,
        original_fragment: originalFragment,
        interpretation: interpretation ?? null,
        category,
        review_status: 'unreviewed',
      }),
      confidence,
      requiresClarification,
    });
  });

  assert(cursor === contentOriginal.length,
    'Capture-part proposals must cover the full original capture without dropping characters.');

  return Object.freeze(validated);
}


const SUGGESTED_DESTINATION_BY_CATEGORY = Object.freeze({
  task: 'task',
  event: 'event',
  request: 'request',
  habit: 'habit',
  goal_subgoal: 'goal',
  project: 'project',
  note_idea: 'note',
  list: 'list',
});

const CONFIRMABLE_INBOX_DESTINATIONS = new Set([
  'task', 'event', 'goal', 'subgoal', 'project', 'note', 'idea', 'list',
]);

/**
 * Preserve the classifier's category when opening manual review.
 * Request and habit intentionally remain selected as unavailable destinations
 * until their owning product phases provide a real write contract.
 */
export function getSuggestedDestinationType(category) {
  return SUGGESTED_DESTINATION_BY_CATEGORY[category] || 'note';
}

/** Prevent unsupported future-phase destinations from being confirmed as another object. */
export function isInboxDestinationReady(destinationType) {
  return CONFIRMABLE_INBOX_DESTINATIONS.has(destinationType);
}

const SPANISH_HOURS = Object.freeze({
  una: 1, uno: 1, un: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6,
  siete: 7, ocho: 8, nueve: 9, diez: 10, once: 11, doce: 12,
  trece: 13, catorce: 14, quince: 15, dieciseis: 16, diecisiete: 17,
  dieciocho: 18, diecinueve: 19, veinte: 20, veintiuno: 21,
  veintiun: 21, veintidos: 22, veintitres: 23,
});

function normalizeSpanishText(value) {
  return String(value || '').normalize('NFKC').toLocaleLowerCase('es')
    .normalize('NFD').replace(/[\u0300-\u036f]/g, '');
}

/** Infer an explicit 24-hour clock time from Spanish capture text without guessing AM/PM. */
export function inferCaptureEventTime(value) {
  const text = normalizeSpanishText(value);
  const match = /\b(?:a\s+las?|para\s+las?)\s+(\d{1,2}|una?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|trece|catorce|quince|dieciseis|diecisiete|dieciocho|diecinueve|veinte|veintiun[oa]?|veintidos|veintitres)(?::(\d{2})|\s+y\s+(media|cuarto)|\s+menos\s+(cuarto))?/u.exec(text);
  if (!match) return '';
  let hour = /^\d+$/.test(match[1]) ? Number(match[1]) : SPANISH_HOURS[match[1]];
  let minute = match[2] ? Number(match[2]) : match[3] === 'media' ? 30 : match[3] === 'cuarto' ? 15 : 0;
  if (match[4] === 'cuarto') {
    hour -= 1;
    minute = 45;
  }
  if (hour < 0 || hour > 23 || minute > 59) return '';
  return String(hour).padStart(2, '0') + ':' + String(minute).padStart(2, '0');
}

/** Infer only explicit relative Spanish dates, using the app's Cuba calendar day. */
export function inferCaptureEventDate(value, { now = new Date(), timeZone = 'America/Havana' } = {}) {
  const text = normalizeSpanishText(value);
  // "de la mañana" and "por la mañana" are time-of-day phrases, not relative dates.
  // Strip those phrases before interpreting standalone "mañana" as tomorrow.
  const relativeDateText = text.replace(/\b(?:de|por)\s+la\s+manana\b/gu, '');
  const offset = /\bpasado\s+manana\b/u.test(relativeDateText) ? 2
    : /\bmanana\b/u.test(relativeDateText) ? 1
      : /\bhoy\b/u.test(relativeDateText) ? 0 : null;
  if (offset === null || !(now instanceof Date) || !Number.isFinite(now.getTime())) return '';

  let dateParts;
  try {
    dateParts = new Intl.DateTimeFormat('en', {
      timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
    }).formatToParts(now).reduce((parts, item) => {
      if (item.type !== 'literal') parts[item.type] = item.value;
      return parts;
    }, {});
  } catch {
    return '';
  }
  const date = new Date(Date.UTC(Number(dateParts.year), Number(dateParts.month) - 1, Number(dateParts.day) + offset));
  return [date.getUTCFullYear(), String(date.getUTCMonth() + 1).padStart(2, '0'),
    String(date.getUTCDate()).padStart(2, '0')].join('-');
}

/** Build the exact temporal contract for an Inbox-confirmed Agenda Event. */
export function buildInboxEventTemporal({ date, time = '', timeZone = 'America/Havana', durationMinutes = 60 } = {}) {
  assert(typeof date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(date), 'A valid Event date is required.');
  const [year, month, day] = date.split('-').map(Number);
  const dateCheck = new Date(Date.UTC(year, month - 1, day));
  assert(dateCheck.getUTCFullYear() === year && dateCheck.getUTCMonth() === month - 1
    && dateCheck.getUTCDate() === day, 'Event date is invalid.');
  if (!time) {
    const endDateExclusive = new Date(Date.UTC(year, month - 1, day + 1)).toISOString().slice(0, 10);
    return Object.freeze({ temporalKind: 'all_day', startDate: date, endDateExclusive });
  }
  assert(typeof time === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(time), 'Event time must use HH:mm.');
  assert(typeof timeZone === 'string' && timeZone.length > 0, 'An IANA timezone is required.');
  assert(Number.isSafeInteger(durationMinutes) && durationMinutes >= 1 && durationMinutes <= 1440,
    'Event duration must be between 1 and 1440 minutes.');
  const [hour, minute] = time.split(':').map(Number);
  const start = Date.UTC(year, month - 1, day, hour, minute);
  const end = new Date(start + durationMinutes * 60_000);
  const endLocalDateTime = [
    end.getUTCFullYear(), String(end.getUTCMonth() + 1).padStart(2, '0'),
    String(end.getUTCDate()).padStart(2, '0'),
  ].join('-') + 'T' + String(end.getUTCHours()).padStart(2, '0') + ':' +
    String(end.getUTCMinutes()).padStart(2, '0');
  return Object.freeze({
    temporalKind: 'zoned_civil',
    timeZone,
    startLocalDateTime: date + 'T' + time,
    endLocalDateTime,
  });
}
