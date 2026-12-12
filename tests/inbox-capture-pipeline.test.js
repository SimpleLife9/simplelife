import test from 'node:test';
import assert from 'node:assert/strict';
import {
  createCaptureRecordDraft,
  getSuggestedDestinationType,
  inferCaptureEventDate,
  inferCaptureEventTime,
  buildInboxEventTemporal,
  INBOX_CATEGORIES,
  isInboxDestinationReady,
  validateCapturePartProposals,
} from '../src/features/inbox/domain/capture-pipeline.js';

test('capture draft preserves the original source at the string boundary', () => {
  const original = '  Comprar café ☕.\nLlamar a Ana.  ';
  const draft = createCaptureRecordDraft({ inputType: 'text', contentOriginal: original });
  assert.deepEqual(draft, { input_type: 'text', content_original: original });
  assert.equal(draft.content_original, original);
  assert.ok(Object.isFrozen(draft));
});

test('capture draft accepts the input types already defined by the database', () => {
  for (const inputType of ['text', 'voice', 'file', 'import']) {
    assert.equal(createCaptureRecordDraft({ inputType, contentOriginal: 'source' }).input_type, inputType);
  }
});

test('capture draft rejects invalid types, non-string content and whitespace-only content', () => {
  assert.throws(() => createCaptureRecordDraft({ inputType: 'audio', contentOriginal: 'voice' }), /input type/);
  assert.throws(() => createCaptureRecordDraft({ inputType: 'text', contentOriginal: 42 }), /string/);
  assert.throws(() => createCaptureRecordDraft({ inputType: 'text', contentOriginal: '  \n  ' }), /blank/);
});

test('a single classification proposal covers the whole capture and stays unreviewed', () => {
  const original = 'Comprar arroz para la casa.';
  const [result] = validateCapturePartProposals(original, [{
    startOffset: 0,
    endOffset: original.length,
    category: 'task',
    confidence: 0.91,
    interpretation: 'Propuesta: crear una tarea.',
    requiresClarification: false,
  }]);

  assert.deepEqual(result, {
    part: {
      part_index: 0,
      original_fragment: original,
      interpretation: 'Propuesta: crear una tarea.',
      category: 'task',
      review_status: 'unreviewed',
    },
    confidence: 0.91,
    requiresClarification: false,
  });
  assert.ok(Object.isFrozen(result));
  assert.ok(Object.isFrozen(result.part));
});

test('multi-item proposals split without changing or omitting source characters', () => {
  const original = 'Comprar café ☕.  Llamar a Ana.\nLeer el informe.';
  const firstEnd = original.indexOf('Llamar');
  const secondEnd = original.indexOf('Leer');
  const result = validateCapturePartProposals(original, [
    {
      startOffset: 0,
      endOffset: firstEnd,
      category: 'task',
      confidence: 0.88,
      requiresClarification: false,
    },
    {
      startOffset: firstEnd,
      endOffset: secondEnd,
      category: 'request',
      confidence: 0.66,
      interpretation: 'Parece una petición; confirmar el destinatario.',
      requiresClarification: true,
    },
    {
      startOffset: secondEnd,
      endOffset: original.length,
      category: 'note_idea',
      confidence: 0.73,
      requiresClarification: false,
    },
  ]);

  assert.equal(result.map((item) => item.part.original_fragment).join(''), original);
  assert.deepEqual(result.map((item) => item.part.part_index), [0, 1, 2]);
  assert.ok(result.every((item) => item.part.review_status === 'unreviewed'));
  assert.equal(result[1].requiresClarification, true);
});

test('all eight roadmap category groups are accepted as suggestions', () => {
  assert.deepEqual(INBOX_CATEGORIES, [
    'task', 'event', 'request', 'habit', 'goal_subgoal', 'project', 'note_idea', 'list',
  ]);
  for (const category of INBOX_CATEGORIES) {
    const original = 'source';
    const [proposal] = validateCapturePartProposals(original, [{
      startOffset: 0,
      endOffset: original.length,
      category,
      confidence: 0.5,
      requiresClarification: true,
    }]);
    assert.equal(proposal.part.category, category);
    assert.equal(proposal.part.review_status, 'unreviewed');
  }
});

test('proposals reject gaps, overlaps and out-of-order ranges', () => {
  const original = 'one two';
  const make = (startOffset, endOffset) => ({
    startOffset, endOffset, category: 'task', confidence: 0.5, requiresClarification: false,
  });
  assert.throws(() => validateCapturePartProposals(original, [make(0, 3), make(4, 7)]), /contiguous/);
  assert.throws(() => validateCapturePartProposals(original, [make(0, 5), make(4, 7)]), /contiguous/);
  assert.throws(() => validateCapturePartProposals(original, [make(4, 7), make(0, 4)]), /contiguous/);
});

test('proposals reject dropped trailing source characters', () => {
  const original = 'do this.';
  assert.throws(() => validateCapturePartProposals(original, [{
    startOffset: 0,
    endOffset: original.length - 1,
    category: 'task',
    confidence: 0.5,
    requiresClarification: false,
  }]), /cover the full original/);
});

test('proposals reject fabricated fragments and blank split fragments', () => {
  assert.throws(() => validateCapturePartProposals('source', [{
    startOffset: 0, endOffset: 6, originalFragment: 'changed',
    category: 'task', confidence: 0.5, requiresClarification: false,
  }]), /exactly match/);
  assert.throws(() => validateCapturePartProposals('   ', [{
    startOffset: 0, endOffset: 3,
    category: 'task', confidence: 0.5, requiresClarification: false,
  }]), /blank/);
});

test('proposals reject invalid categories, confidence and missing clarification decision', () => {
  const base = {
    startOffset: 0, endOffset: 6, category: 'unknown',
    confidence: 0.5, requiresClarification: false,
  };
  assert.throws(() => validateCapturePartProposals('source', [base]), /category/);
  assert.throws(() => validateCapturePartProposals('source', [{ ...base, category: 'task', confidence: 1.1 }]), /confidence/);
  assert.throws(() => validateCapturePartProposals('source', [{ ...base, category: 'task', confidence: Number.NaN }]), /confidence/);
  assert.throws(() => validateCapturePartProposals('source', [{ ...base, category: 'task', confidence: 0.5, requiresClarification: undefined }]), /clarification/);
});

test('proposals reject unsupported interpretation data', () => {
  assert.throws(() => validateCapturePartProposals('source', [{
    startOffset: 0, endOffset: 6, category: 'task',
    confidence: 0.5, interpretation: { text: 'not plain text' }, requiresClarification: false,
  }]), /plain text/);
});


test('request and habit suggestions remain their own destinations instead of becoming tasks', () => {
  assert.equal(getSuggestedDestinationType('request'), 'request');
  assert.equal(getSuggestedDestinationType('habit'), 'habit');
  assert.equal(getSuggestedDestinationType('task'), 'task');
  assert.equal(getSuggestedDestinationType('event'), 'event');
  assert.equal(getSuggestedDestinationType('goal_subgoal'), 'goal');
  assert.equal(getSuggestedDestinationType('project'), 'project');
  assert.equal(getSuggestedDestinationType('note_idea'), 'note');
  assert.equal(getSuggestedDestinationType('list'), 'list');
  assert.equal(getSuggestedDestinationType('unknown'), 'note');
});

test('future-phase request and habit destinations cannot be confirmed as another object', () => {
  for (const destination of ['task', 'event', 'goal', 'subgoal', 'project', 'note', 'idea', 'list']) {
    assert.equal(isInboxDestinationReady(destination), true, destination + ' should remain confirmable');
  }
  assert.equal(isInboxDestinationReady('request'), false);
  assert.equal(isInboxDestinationReady('habit'), false);
  assert.equal(isInboxDestinationReady('unknown'), false);
});

test('Spanish capture date and time are inferred from natural language without guessing AM/PM', () => {
  assert.equal(inferCaptureEventTime('mañana a las 10'), '10:00');
  assert.equal(inferCaptureEventTime('mañana a las diez'), '10:00');
  assert.equal(inferCaptureEventTime('Reunión a las diez y media'), '10:30');
  assert.equal(inferCaptureEventTime('Reunión para las nueve menos cuarto'), '08:45');
  assert.equal(inferCaptureEventTime('Reunión a las 10:30'), '10:30');
  assert.equal(inferCaptureEventTime('mañana'), '');
  assert.equal(inferCaptureEventTime('a las 25'), '');
  assert.equal(inferCaptureEventDate('mañana a las diez', {
    now: new Date('2026-12-05T16:00:00.000Z'), timeZone: 'America/Havana',
  }), '2026-12-06');
  assert.equal(inferCaptureEventDate('manana a las diez', {
    now: new Date('2026-12-31T16:00:00.000Z'), timeZone: 'America/Havana',
  }), '2027-01-01');
  assert.equal(inferCaptureEventDate('pasado mañana', {
    now: new Date('2026-12-05T16:00:00.000Z'), timeZone: 'America/Havana',
  }), '2026-12-07');
  assert.equal(inferCaptureEventDate('Reunión con Ana', {
    now: new Date('2026-12-05T16:00:00.000Z'), timeZone: 'America/Havana',
  }), '');
  assert.equal(inferCaptureEventDate('Reunión a las diez de la mañana', {
    now: new Date('2026-12-05T16:00:00.000Z'), timeZone: 'America/Havana',
  }), '');
  assert.equal(inferCaptureEventDate('mañana a las diez de la mañana', {
    now: new Date('2026-12-05T16:00:00.000Z'), timeZone: 'America/Havana',
  }), '2026-12-06');
});

test('Inbox Event preserves a clock time as zoned civil time with a one-hour duration', () => {
  assert.deepEqual(buildInboxEventTemporal({ date: '2026-12-05', time: '10:00' }), {
    temporalKind: 'zoned_civil',
    timeZone: 'America/Havana',
    startLocalDateTime: '2026-12-05T10:00',
    endLocalDateTime: '2026-12-05T11:00',
  });
});

test('timed Inbox Event duration crosses midnight safely and blank time remains all-day', () => {
  assert.deepEqual(buildInboxEventTemporal({ date: '2026-12-05', time: '23:30' }), {
    temporalKind: 'zoned_civil',
    timeZone: 'America/Havana',
    startLocalDateTime: '2026-12-05T23:30',
    endLocalDateTime: '2026-12-06T00:30',
  });
  assert.deepEqual(buildInboxEventTemporal({ date: '2026-12-05' }), {
    temporalKind: 'all_day', startDate: '2026-12-05', endDateExclusive: '2026-12-06',
  });
  assert.throws(() => buildInboxEventTemporal({ date: '2026-02-30', time: '10:00' }), /invalid/);
});

test('Inbox relative date uses Havana civil day even after UTC midnight',()=>{
 assert.equal(inferCaptureEventDate('mañana a las diez',{now:new Date('2026-12-12T02:00:00.000Z'),timeZone:'America/Havana'}),'2026-12-12');
});
