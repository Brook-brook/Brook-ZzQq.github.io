// Produce an actual public runtime fixture; never hand-author events/results.
import { readFile, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
import { runAcceptanceSuite, validateAcceptanceReport } from '../assets/js/atlas/acceptance-models.js';

const registry = JSON.parse(await readFile(new URL('../_data/agent_acceptance.json', import.meta.url), 'utf8'));
const catalog = JSON.parse(await readFile(new URL('../_includes/agent-starter/catalog.json', import.meta.url), 'utf8'));
const report = validateAcceptanceReport(runAcceptanceSuite(registry, catalog));
const text = JSON.stringify(report, null, 2) + '\n';
const path = new URL('../_includes/agent-acceptance/sample-report.json', import.meta.url);
assert.ok(Buffer.byteLength(text) <= 256 * 1024, 'bounded public report fixture');
assert.ok(process.argv.slice(2).every(arg => arg === '--check'), 'only --check is supported');
if (process.argv.includes('--check')) assert.equal(await readFile(path, 'utf8'), text, 'regenerate the actual original fixture after inspecting source changes');
else await writeFile(path, text);
console.log(`PASS actual Agent acceptance fixture: ${report.results.length} bounded runtime executions, no model or private inputs`);
