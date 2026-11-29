import { chromium } from 'playwright';
import AxeBuilder from '@axe-core/playwright';
import assert from 'node:assert/strict';
import { mkdir, readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { validateAcceptanceReport } from '../assets/js/atlas/acceptance-models.js';
import { expectedLearningIds } from './expected-learning.mjs';

const base = (process.env.ATLAS_BASE_URL || 'http://127.0.0.1:4173/Brook-ZzQq.github.io').replace(/\/$/, '');
const prefix = new URL(base).pathname.replace(/\/$/, '');
const shots = process.env.ACCEPTANCE_SHOT_DIR || 'work/acceptance-browser';
const key = 'brooks-universe.learning.v1', legacyRaw = await readFile('tests/fixtures/learning-v1-53.json', 'utf8'), legacy = JSON.parse(legacyRaw);
const current = await expectedLearningIds();
const added = ['acceptance-stop-contract', 'acceptance-claim-boundary', 'acceptance-judge-denominators', 'acceptance-development-scope'];
const archiveManifest = JSON.parse(await readFile('assets/examples/agent-acceptance.manifest.json', 'utf8'));
assert.deepEqual(current.steps.slice(0, Object.keys(legacy.entries).length + added.length), [...Object.keys(legacy.entries), ...added], 'frozen historical53 plus the four acceptance IDs keep their exact prefix; later routes may append');
assert.ok(current.paths.includes('agent-acceptance'));
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || (process.env.CI ? chromium.executablePath() : '/usr/bin/chromium'), args: ['--no-sandbox'] });
await mkdir(shots, { recursive: true });
const layout = async page => assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), 'no horizontal page overflow');
const a11y = async page => assert.deepEqual((await new AxeBuilder({ page }).analyze()).violations.map(v => ({ id: v.id, nodes: v.nodes.map(n => n.target) })), []);
try {
  for (const width of [390, 768, 1440]) for (const theme of ['dark', 'light']) {
    const context = await browser.newContext({ viewport: { width, height: 900 }, reducedMotion: 'reduce', acceptDownloads: true });
    const privateAccess = [], errors = [], missing = [], requests = [];
    await context.exposeFunction('acceptancePrivateAccess', (kind, key) => privateAccess.push({ kind, key }));
    await context.addInitScript(theme => {
      localStorage.setItem('atlas-theme', theme);
      const keys = ['brooks-universe.learning.v1', 'brooks-universe.observatory.v1'];
      for (const key of keys) localStorage.setItem(key, 'ACCEPTANCE_SYNTHETIC_PRIVATE_SENTINEL');
      for (const name of ['getItem', 'setItem', 'removeItem']) {
        const original = Storage.prototype[name];
        Storage.prototype[name] = function (key, ...args) {
          if (keys.includes(key)) window.acceptancePrivateAccess(name, key);
          return original.call(this, key, ...args);
        };
      }
    }, theme);
    const page = await context.newPage();
    page.on('pageerror', e => errors.push(e.message));
    page.on('response', r => { if (r.url().startsWith(base) && r.status() >= 400) missing.push(r.url()); });
    page.on('request', r => requests.push({ url: r.url(), method: r.method() }));
    await page.goto(base + '/study/ai/');
    await page.locator('[data-entry-control]:visible').waitFor();
    assert.equal(await page.locator('[data-entry-panel]:visible').count(), 1);
    assert.ok(await page.locator('#ai-entry-title').evaluate(n => n.getBoundingClientRect().top < innerHeight), 'the next-step entry appears in the initial viewport');
    assert.ok(await page.locator('[data-entry-panel]:visible a').first().evaluate(n => n.getBoundingClientRect().bottom <= innerHeight), 'the first concrete action is reachable in the initial viewport');
    for (const [id, read, lab, practice] of [
      ['json-first', '/knowledge/python-json-contracts/', '/playground/python/#json-contracts', 'api-json-types'],
      ['agent-first', '/knowledge/agent-loop-basics/', '/playground/agent-runtime/', 'agent-control-loop'],
      ['mcp-next', '/knowledge/skills-mcp-boundaries/', '/knowledge/agent-mcp-bridge/#run', 'agent-bridge-envelope'],
      ['acceptance', '/knowledge/agent-acceptance-contracts/', '/playground/agent-acceptance/', 'acceptance-claim-boundary']
    ]) {
      await page.selectOption('#ai-entry-choice', id);
      const links = page.locator(`[data-entry-panel="${id}"] a`);
      assert.deepEqual(await links.evaluateAll(nodes => nodes.map(n => n.getAttribute('href'))), [prefix + read, prefix + lab, prefix + '/study/practice/#' + practice]);
      assert.equal(await page.locator('[data-entry-panel]:visible').count(), 1);
      assert.equal(await page.locator('#ai-entry-choice').evaluate(n => n === document.activeElement || document.activeElement.tagName === 'BODY'), true);
    }
    await layout(page); await a11y(page);
    await page.screenshot({ path: `${shots}/entry-${width}-${theme}.png`, fullPage: true });
    await page.locator('[data-entry-panel="acceptance"] a').nth(1).click();
    await page.waitForURL(base + '/playground/agent-acceptance/');
    await page.locator('#acceptance-controls:not([disabled])').waitFor();
    assert.ok(await page.locator('#acceptance-results').isHidden(), 'no suite runs on arrival');
    await page.locator('#acceptance-run').focus(); await page.keyboard.press('Enter');
    await page.locator('#acceptance-results:visible').waitFor();
    assert.equal(await page.locator('#acceptance-run').evaluate(n => n === document.activeElement), true, 'running retains the button focus');
    assert.equal(await page.locator('#acceptance-case option').count(), 12);
    assert.deepEqual(await page.locator('.acceptance-metrics dd').allTextContents(), ['4 / 12', '4 / 4', '4 / 8', '11 / 12', '1 / 4', '0 / 8', '12 / 12', '0 / 4', '0 / 8']);
    await page.selectOption('#acceptance-case', 'walking-claim');
    assert.deepEqual(await page.locator('#acceptance-verdicts strong').allTextContents(), ['接受', '接受', '拒绝']);
    assert.equal(await page.locator('#acceptance-checks [data-passed="false"]').count(), 1);
    assert.match(await page.locator('#acceptance-checks [data-passed="false"]').innerText(), /结构化说明边界/);
    await page.locator('#acceptance-case-jump').click();
    assert.equal(await page.locator('#acceptance-case-title').evaluate(n => n === document.activeElement), true);
    await page.locator('#acceptance-return').click();
    assert.equal(await page.locator('#acceptance-case').evaluate(n => n === document.activeElement), true);
    await layout(page); await a11y(page);
    await page.screenshot({ path: `${shots}/walking-claim-${width}-${theme}.png`, fullPage: true });
    let waiting = page.waitForEvent('download'); await page.locator('#acceptance-export').click();
    const download = await waiting, full = JSON.parse(await readFile(await download.path(), 'utf8'));
    assert.equal(download.suggestedFilename(), 'brooks-agent-acceptance.json');
    validateAcceptanceReport(full);
    assert.deepEqual(full.summary.map(s => [s.correct, s.false_accept, s.false_reject]), [[4, 4, 4], [11, 1, 0], [12, 0, 0]]);
    assert.equal(full.results.find(r => r.id === 'retry').record.run.counters.dispatch_attempts, 3);
    assert.equal(full.results.find(r => r.id === 'redelivery').record.run.counters.dispatch_attempts, 2);
    assert.equal(full.catalog.checked, '2026-11-02'); assert.equal(full.model_called, false);
    for (const [group, expected] of [['guard', [false, false, false, false]], ['normal', [true, true, true, true]], ['fault', [true, true, true, true]]]) {
      await page.selectOption('#acceptance-group', group);
      assert.ok(await page.locator('#acceptance-export').isDisabled(), 'unapplied settings cannot export stale group');
      assert.match(await page.locator('#acceptance-status').innerText(), /仍显示上次/);
      assert.equal(await page.locator('#acceptance-case option').count(), group === 'guard' ? 12 : 4, 'old result stays until explicit run');
      await page.locator('#acceptance-run').click();
      waiting = page.waitForEvent('download'); await page.locator('#acceptance-export').click();
      const result = JSON.parse(await readFile(await (await waiting).path(), 'utf8')); validateAcceptanceReport(result);
      assert.equal(result.group, group); assert.equal(result.results.length, 4);
      assert.deepEqual(result.results.map(r => r.inspection.decisions.finished), expected);
      if (group === 'normal') { assert.ok(result.summary.every(s => s.false_accept_rate === null)); assert.equal((await page.locator('.acceptance-metrics dd').allTextContents()).filter(t => t === '—').length, 3); }
      if (group === 'fault') assert.ok(result.summary.every(s => s.false_reject_rate === null));
    }
    await page.reload(); await page.locator('#acceptance-controls:not([disabled])').waitFor();
    assert.equal(await page.locator('#acceptance-group').inputValue(), 'all'); assert.ok(await page.locator('#acceptance-results').isHidden());
    for (const slug of ['agent-acceptance-contracts', 'agent-evaluation-sets']) {
      await page.goto(base + '/knowledge/' + slug + '/');
      assert.match(await page.locator('.prose').innerText(), /AI 辅助/);
      assert.ok(await page.locator('.prose a[href*="/blob/"]').count() >= 2);
      assert.equal(await page.locator('[data-note-question]').count(), 2);
      assert.equal(await page.locator('.note-end a').filter({ hasText: '打开对应实验' }).getAttribute('href'), prefix + '/playground/agent-acceptance/');
      if (slug === 'agent-acceptance-contracts') {
        const waiting = page.waitForEvent('download'); await page.getByRole('link', { name: '下载验收复核项目', exact: true }).click();
        const download = await waiting, bytes = await readFile(await download.path());
        assert.equal(download.suggestedFilename(), 'brook-agent-acceptance.zip');
        assert.equal(bytes.length, archiveManifest.archive.bytes);
        assert.equal(createHash('sha256').update(bytes).digest('hex'), archiveManifest.archive.sha256);
      }
      await layout(page); await a11y(page);
    }
    await page.goto(base + '/search/'); await page.locator('[data-open-site-search]').click();
    const dialog = page.locator('[data-site-search-dialog]');
    await dialog.locator('#site-search-query').fill('误放行');
    await dialog.locator('[data-search-kind="lab"]').click();
    assert.equal(await dialog.getByRole('link', { name: 'Agent 验收工作坊', exact: true }).getAttribute('href'), prefix + '/playground/agent-acceptance/');
    assert.deepEqual(privateAccess, []); assert.deepEqual(errors, []); assert.deepEqual(missing, []);
    assert.ok(requests.every(r => r.method === 'GET' && new URL(r.url).origin === new URL(base).origin && !r.url.includes('ACCEPTANCE_SYNTHETIC_PRIVATE_SENTINEL')));
    await context.close();
  }

  for (const route of ['paths', 'practice']) {
    const context = await browser.newContext({ viewport: { width: 390, height: 844 }, acceptDownloads: true });
    await context.addInitScript(({ key, raw }) => { if (localStorage.getItem(key) === null) localStorage.setItem(key, raw); }, { key, raw: legacyRaw });
    const page = await context.newPage(); await page.goto(base + `/study/${route}/#acceptance-stop-contract`);
    await page.waitForFunction(() => !document.getElementById('learning-export').closest('[hidden]'));
    assert.deepEqual(await page.locator('[data-learning-step]').evaluateAll(nodes => nodes.map(n => n.dataset.learningStep)), current.steps);
    assert.equal(await page.evaluate(key => localStorage.getItem(key), key), legacyRaw, 'opening preserves exact historical53 raw bytes');
    let waiting = page.waitForEvent('download'); await page.locator('#learning-export').click();
    assert.deepEqual(JSON.parse(await readFile(await (await waiting).path(), 'utf8')), legacy);
    for (const id of added) {
      await page.goto(base + `/study/${route}/#${id}`);
      const step = page.locator(`[data-learning-step="${id}"]`);
      if (route === 'paths') await step.locator('.learning-entry summary').click();
      await step.locator('textarea').fill(`Explicit synthetic acceptance ${id}: <literal> 🪻`);
      await step.locator('[data-step-complete]').check();
    }
    waiting = page.waitForEvent('download'); await page.locator('#learning-export').click();
    const extended = JSON.parse(await readFile(await (await waiting).path(), 'utf8'));
    assert.equal(Object.keys(extended.entries).length, 57);
    for (const [id, value] of Object.entries(legacy.entries)) assert.deepEqual(extended.entries[id], value);
    for (const id of added) assert.deepEqual(extended.entries[id], { completed: true, note: `Explicit synthetic acceptance ${id}: <literal> 🪻` });
    await context.close();
  }

  const native = await browser.newContext({ javaScriptEnabled: false, viewport: { width: 390, height: 844 } });
  const page = await native.newPage(); await page.goto(base + '/study/ai/');
  assert.equal(await page.locator('[data-entry-panel]:visible').count(), 4); assert.ok(await page.locator('[data-entry-control]').isHidden());
  await page.goto(base + '/playground/agent-acceptance/');
  assert.ok(await page.locator('#acceptance-run').isDisabled());
  await page.locator('.acceptance-directory > summary').click(); assert.equal(await page.locator('.acceptance-directory li:visible').count(), 12);
  await layout(page); await page.screenshot({ path: `${shots}/native-directory-390.png`, fullPage: true }); await native.close();
  for (const width of [320, 390]) {
    const context = await browser.newContext({ viewport: { width, height: 640 }, reducedMotion: 'reduce' });
    const page = await context.newPage();
    for (const path of ['/study/ai/', '/playground/agent-acceptance/']) {
      await page.goto(base + path); await layout(page);
      if (path.includes('agent-acceptance')) await page.locator('#acceptance-run').click();
      await page.evaluate(() => {
        const fonts = [...document.querySelectorAll('#main, #main *')].map(n => [n, parseFloat(getComputedStyle(n).fontSize)]);
        document.documentElement.style.fontSize = '32px';
        for (const [node, size] of fonts) node.style.setProperty('font-size', `${size * 2}px`, 'important');
      });
      await layout(page); assert.equal(await page.evaluate(() => document.getAnimations().filter(a => a.playState === 'running').length), 0);
    }
    await context.close();
  }
  const malformed = await browser.newContext({ viewport: { width: 390, height: 844 }, reducedMotion: 'reduce' });
  const badPage = await malformed.newPage();
  await badPage.route('**/playground/agent-acceptance/', async route => {
    const response = await route.fetch(), html = await response.text();
    await route.fulfill({ response, body: html.replace(/(<script type="application\/json" data-acceptance-registry>).*?(<\/script>)/s, '$1{"schema_version":2}$2') });
  });
  await badPage.goto(base + '/playground/agent-acceptance/');
  await badPage.waitForFunction(() => document.getElementById('acceptance-status').dataset.error === 'true');
  assert.ok(await badPage.locator('#acceptance-run').isDisabled());
  await badPage.locator('.acceptance-directory > summary').click();
  assert.equal(await badPage.locator('.acceptance-directory li:visible').count(), 12, 'a corrupt enhancement never removes native public definitions');
  await malformed.close();
  const reduced = await browser.newContext({ reducedMotion: 'no-preference' });
  await reduced.addInitScript(() => addEventListener('pagereveal', event => { window.acceptanceNavigationTransition = Boolean(event.viewTransition); }));
  const reducedPage = await reduced.newPage(); await reducedPage.goto(base + '/study/ai/');
  await reducedPage.emulateMedia({ reducedMotion: 'reduce' });
  await reducedPage.locator('.ai-learning-jumps a[href$="/study/ai-foundations/"]').click();
  await reducedPage.waitForURL(base + '/study/ai-foundations/');
  await reducedPage.waitForFunction(() => typeof window.acceptanceNavigationTransition === 'boolean');
  assert.equal(await reducedPage.evaluate(() => window.acceptanceNavigationTransition), false, 'live reduced motion opts universe pages out of actual cross-document transitions');
  await reduced.close();
  console.log('PASS Agent acceptance: actual12-case replay/export and three independent authored-oracle summaries; explicit groups with undefined denominators; four native next-step entries and two sourced notes; historical53 raw/export plus four manual additions;390/768/1440×themes, axe,320/actual doubled text, keyboard/no-JS/reduced motion, no private-store access or runtime network. DOM scaling is not full browser zoom.');
} finally { await browser.close(); }
