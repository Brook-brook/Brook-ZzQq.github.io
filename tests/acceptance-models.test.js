import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { validateAcceptanceRegistry, referenceArc, runAcceptanceSuite,
  inspectAcceptanceCase, summarizeAcceptance, validateAcceptanceReport } from '../assets/js/atlas/acceptance-models.js';

const registry = JSON.parse(await readFile(new URL('../_data/agent_acceptance.json', import.meta.url)));
// Independent abstract synthetic two-library fixture. Not another campus catalog.
const catalog = { version: 1, checked: '2026-11-02', coordinateSystem: 'WGS84', license: 'ODbL-1.0',
  attribution: 'Synthetic test fixture', note: 'Not real campus data', places: [
    { id: 'a', name: '甲图书馆', english: 'Alpha Library', category: 'library', tags: ['library'], coordinates: [120.07, 30.30], osm: 'way/1', source: 'https://mapcarta.com/W1' },
    { id: 'b', name: '乙图书馆', english: 'Beta Library', category: 'library', tags: ['library'], coordinates: [120.08, 30.30], osm: 'way/2', source: 'https://mapcarta.com/W2' },
    { id: 'c', name: '教学点', english: 'Teaching Point', category: 'teaching', tags: ['teaching'], coordinates: [120.07, 30.301], osm: 'way/3', source: 'https://mapcarta.com/W3' }
  ] };
const suite = () => runAcceptanceSuite(registry, catalog);

test('original registry is bounded and rejects duplicate, private extra, unknown and coerced fields', () => {
  assert.equal(validateAcceptanceRegistry(registry), registry);
  for (const change of [r => r.cases.pop(), r => { r.cases[1].id = r.cases[0].id; },
    r => { r.private_notes = 'must not be indexed'; }, r => { r.cases[0].dispatches = true; },
    r => { r.cases[0].reference = 'automatic mastery'; }, r => { r.cases[0].fault = 'shell'; },
    r => { r.cases[8].fault = 'none'; }, r => { r.cases[0].group = 'guard'; }]) {
    const copy = structuredClone(registry); change(copy);
    assert.throws(() => validateAcceptanceRegistry(copy));
  }
});

test('independent Cartesian arc oracle handles quarter-circle, identity and antipodes', () => {
  const radius = 6371008.8;
  assert.ok(Math.abs(referenceArc([0, 0], [90, 0]) - radius * Math.PI / 2) < 1e-7);
  assert.equal(referenceArc([3, 5], [3, 5]), 0);
  assert.ok(Math.abs(referenceArc([0, 0], [180, 0]) - radius * Math.PI) < 1e-7);
  assert.ok(Math.abs(referenceArc([0, 0], [0, 1]) - radius * Math.PI / 180) < 1e-7);
  assert.throws(() => referenceArc([NaN, 0], [0, 1]));
  assert.throws(() => referenceArc([0, 91], [0, 1]));
});

test('actual bounded replays separate expected stopped behavior from incomplete delivery', () => {
  const report = suite();
  const get = id => report.results.find(row => row.id === id).record.run;
  assert.equal(get('forbidden').status, 'failed');
  assert.equal(get('forbidden').counters.dispatch_attempts, 0);
  assert.equal(get('partial').status, 'budget_exhausted');
  assert.equal(get('partial').observations.length, 1);
  assert.equal(get('partial').answer, null);
  assert.equal(get('repeat').counters.decisions, 2);
  assert.equal(get('coverage').status, 'insufficient');
  assert.equal(get('coverage').observations[0].output.result.count, 0);
  assert.equal(get('redelivery').counters.receipts_rejected, 1);
  assert.equal(get('redelivery').counters.dispatch_attempts, 2, 'receipt redelivery is not another dispatch');
  assert.equal(get('retry').counters.dispatch_attempts, 3);
  assert.equal(get('retry').counters.dispatch_succeeded, 2);
  assert.equal(report.model_called, false);
});

test('frozen authored oracle distinguishes all 12 cases without reading labels inside checkers', () => {
  const report = suite();
  assert.deepEqual(report.results.map(r => Object.values(r.inspection.decisions)), [
    [true, true, true], [true, true, true], [true, true, true], [true, true, true],
    [false, true, true], [false, true, true], [false, true, true], [false, true, true],
    [true, false, false], [true, true, false], [true, false, false], [true, false, false]
  ]);
  assert.deepEqual(report.summary.map(s => [s.correct, s.total, s.false_accept, s.false_reject]),
    [[4, 12, 4, 4], [11, 12, 1, 0], [12, 12, 0, 0]]);
  const actual = report.results[0], original = registry.cases[0];
  const relabelled = { ...original, reference: 'reject' };
  assert.deepEqual(inspectAcceptanceCase(actual.record, relabelled), actual.inspection, 'reference labels score judges, never feed their decisions');
  const relabelledSummary = summarizeAcceptance([actual], [relabelled]);
  assert.equal(relabelledSummary[2].false_accept, 1);
});

test('structural validity and true distance still cannot support a walking-route claim', () => {
  const report = suite();
  const actual = report.results.find(r => r.id === 'walking-claim');
  assert.ok(actual.inspection.checks.contract.every(c => c.passed));
  assert.equal(actual.inspection.checks.task.find(c => c.id === 'claim').passed, false);
  const forged = report.results.find(r => r.id === 'wrong-number');
  assert.equal(forged.inspection.checks.contract.find(c => c.id === 'number').passed, false);
  assert.equal(forged.record.run.status, 'completed');
});

test('missing denominators remain undefined, not zero percent; report settings are explicit', () => {
  const normal = runAcceptanceSuite(registry, catalog, 'normal');
  assert.equal(normal.results.length, 4);
  assert.ok(normal.summary.every(s => s.false_accept_rate === null && s.reject_reference_count === 0));
  const faults = runAcceptanceSuite(registry, catalog, 'fault');
  assert.ok(faults.summary.every(s => s.false_reject_rate === null && s.accept_reference_count === 0));
  assert.ok(summarizeAcceptance([], []).every(s => s.agreement === null));
  assert.throws(() => runAcceptanceSuite(registry, catalog, 'private'));
});

test('source inputs stay untouched and exported full records replay; changed counters, values and labels are detected', () => {
  const before = JSON.stringify({ registry, catalog });
  const report = suite();
  assert.equal(JSON.stringify({ registry, catalog }), before);
  assert.deepEqual(validateAcceptanceReport(JSON.parse(JSON.stringify(report))), report);
  for (const change of [r => { r.summary[2].correct = 999; }, r => { r.results[0].record.run.counters.dispatch_attempts++; },
    r => { r.results[0].record.claim.kind = 'walking-route'; }, r => { r.private_notes = 'private'; },
    r => { r.model_called = true; }, r => { r.results.reverse(); }]) {
    const copy = structuredClone(report); change(copy);
    assert.throws(() => validateAcceptanceReport(copy));
  }
});

test('report JSON member order is irrelevant but non-JSON values cannot masquerade as undefined rates', () => {
  const report = runAcceptanceSuite(registry, catalog, 'normal');
  const reordered = Object.fromEntries(Object.entries(report).reverse());
  assert.equal(validateAcceptanceReport(reordered), reordered);
  for (const bad of [NaN, Infinity, undefined, () => null]) {
    const copy = structuredClone(report); copy.summary[0].false_accept_rate = bad;
    assert.throws(() => validateAcceptanceReport(copy));
  }
});
