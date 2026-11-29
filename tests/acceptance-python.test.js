import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { spawnSync } from 'node:child_process';
import { runAcceptanceSuite } from '../assets/js/atlas/acceptance-models.js';

test('the exact public ZIP runs ten stdlib checks and audits fresh actual JS runs in all four groups', async () => {
  const fixture = spawnSync(process.execPath, ['tools/generate-acceptance-report.mjs', '--check'], { encoding: 'utf8', timeout: 15000 });
  assert.equal(fixture.status, 0, fixture.stderr);
  const registry = JSON.parse(await readFile('_data/agent_acceptance.json', 'utf8'));
  const catalog = JSON.parse(await readFile('_includes/agent-starter/catalog.json', 'utf8'));
  const reports = ['all', 'normal', 'guard', 'fault'].map(group => runAcceptanceSuite(registry, catalog, group));
  const run = spawnSync('python3', ['-I', '-S', '-B', 'tools/check-acceptance-package.py', '--stdin', '--json'], {
    input: JSON.stringify(reports), encoding: 'utf8', timeout: 60000, maxBuffer: 2 * 1024 * 1024
  });
  assert.equal(run.status, 0, run.stderr); assert.match(run.stderr, /Ran 10 tests/);
  const actual = JSON.parse(run.stdout).records;
  assert.equal(actual.length, 5);
  for (const [index, expected] of [reports[0], ...reports].entries()) {
    assert.equal(actual[index].group, expected.group); assert.equal(actual[index].model_called, false);
    assert.deepEqual(actual[index].summary, expected.summary);
    assert.deepEqual(actual[index].results, expected.results.map(row => ({ id: row.id,
      checks: Object.fromEntries([...row.inspection.checks.contract, ...row.inspection.checks.task].map(check => [check.id, check.passed])),
      decisions: row.inspection.decisions })));
  }
  assert.deepEqual(actual[0].summary.map(s => s.correct), [4, 11, 12]);
});
