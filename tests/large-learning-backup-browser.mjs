import { chromium } from 'playwright';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { expectedLearningIds } from './expected-learning.mjs';
import { LEARNING_KEY, MAX_BACKUP_BYTES, parseLearningBackup } from '../assets/js/atlas/learning-models.js';

const base = (process.env.ATLAS_BASE_URL || 'http://127.0.0.1:4173/Brook-ZzQq.github.io').replace(/\/$/, '');
const { steps } = await expectedLearningIds(), ids = new Set(steps);
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || (process.env.CI ? chromium.executablePath() : '/usr/bin/chromium'), args: ['--no-sandbox'] });
const stored = page => page.evaluate(key => localStorage.getItem(key), LEARNING_KEY);
async function download(page) {
  const waiting = page.waitForEvent('download'); await page.locator('#learning-export').click();
  const file = await waiting;
  assert.equal(file.suggestedFilename(), 'brooks-learning-backup.json');
  return readFile(await file.path());
}
async function upload(page, bytes) {
  await page.locator('#learning-import').setInputFiles({ name: 'synthetic-large-v1.json', mimeType: 'application/json', buffer: bytes });
}
const ready = page => page.waitForFunction(() => document.querySelector('[data-learning-workspace]').dataset.learningReady === 'true');
try {
  for (const route of ['paths', 'practice']) for (const [kind, character] of [['Chinese', '知'], ['escaped-control', '\u0000'], ['unpaired-UTF16', '\ud800']]) {
    const state = { version: 1, entries: Object.fromEntries(steps.map(id => [id, { completed: true, note: character.repeat(2000) }])) };
    const raw = JSON.stringify(state, null, 2), errors = [], missing = [], requests = [];
    assert.ok(Buffer.byteLength(raw) > 256 * 1024 && Buffer.byteLength(raw) <= MAX_BACKUP_BYTES);
    const source = await browser.newContext({ viewport: { width: 390, height: 844 }, acceptDownloads: true, reducedMotion: 'reduce' });
    await source.addInitScript(({ key, raw }) => { if (localStorage.getItem(key) === null) localStorage.setItem(key, raw); }, { key: LEARNING_KEY, raw });
    const page = await source.newPage();
    const watch = page => {
      page.on('pageerror', e => errors.push(e.message));
      page.on('response', r => { if (r.url().startsWith(base) && r.status() >= 400) missing.push(r.url()); });
      page.on('request', r => requests.push({ url: r.url(), method: r.method() }));
    };
    watch(page);
    await page.goto(base + `/study/${route}/`); await ready(page);
    assert.equal(await stored(page), raw, 'opening a valid full journal preserves exact original raw bytes');
    assert.ok(await page.locator('#learning-raw-recovery').isHidden(), 'a valid large journal is not mistaken for corrupt storage');
    assert.match(await page.locator('#learning-progress').textContent(), new RegExp(`${steps.length} / ${steps.length}`));
    assert.equal(await page.locator(`[data-learning-step="${steps.at(-1)}"] textarea`).inputValue(), character.repeat(2000));
    const bytes = await download(page);
    assert.ok(bytes.length > 256 * 1024 && bytes.length <= MAX_BACKUP_BYTES, 'use actual downloaded bytes above the prior cap');
    assert.deepEqual(parseLearningBackup(bytes.toString('utf8'), ids), state);
    assert.equal(await stored(page), raw, 'export also does not normalize the source journal');
    await source.close();

    const local = { version: 1, entries: { [steps[0]]: { completed: false, note: 'Synthetic occupied local record wins' } } };
    const localRaw = JSON.stringify(local), recipient = await browser.newContext({ viewport: { width: 390, height: 844 }, acceptDownloads: true, reducedMotion: 'reduce' });
    await recipient.addInitScript(({ key, raw }) => { if (localStorage.getItem(key) === null) localStorage.setItem(key, raw); }, { key: LEARNING_KEY, raw: localRaw });
    const restored = await recipient.newPage(); watch(restored);
    await restored.goto(base + `/study/${route}/`); await ready(restored);
    await upload(restored, bytes);
    await restored.locator('#learning-import-preview').waitFor({ state: 'visible' });
    assert.equal(await restored.locator('#learning-import-details li').count(), steps.length);
    assert.match(await restored.locator('#learning-import-summary').textContent(), new RegExp(`可补入 ${steps.length - 1} 条`));
    assert.equal(await stored(restored), localRaw, 'preview never writes a large backup');
    await restored.locator('#learning-import-cancel').click();
    assert.equal(await stored(restored), localRaw, 'cancel preserves the original occupied local record');
    await upload(restored, bytes); await restored.locator('#learning-import-preview').waitFor({ state: 'visible' });
    await restored.locator('#learning-import-confirm').click();
    const expected = { version: 1, entries: { ...state.entries, ...local.entries } };
    const mergedRaw = await stored(restored);
    assert.deepEqual(JSON.parse(mergedRaw), expected, 'explicit merge retains all long notes and local priority');
    await restored.reload(); await ready(restored);
    assert.equal(await stored(restored), mergedRaw, 'reopening the merged journal performs no hidden rewrite');
    assert.ok(await restored.locator('#learning-raw-recovery').isHidden());
    assert.equal(await restored.locator(`[data-learning-step="${steps.at(-1)}"] textarea`).inputValue(), character.repeat(2000));
    assert.deepEqual(parseLearningBackup((await download(restored)).toString('utf8'), ids), expected);

    for (const [bad, message] of [[Buffer.alloc(MAX_BACKUP_BYTES + 1, 120), '1 MiB'],
      [Buffer.from(JSON.stringify({ version: 1, entries: { unknown: { completed: true, note: 'Synthetic' } } })), '未知步骤'],
      [Buffer.from(JSON.stringify({ version: 1, entries: { [steps[0]]: { completed: true, note: 'x'.repeat(2001) } } })), '2000']]) {
      await upload(restored, bad);
      await restored.waitForFunction(text => document.getElementById('learning-backup-feedback').textContent.includes(text), message);
      assert.ok(await restored.locator('#learning-import-preview').isHidden());
      assert.equal(await stored(restored), mergedRaw, 'oversized/invalid data cannot partly overwrite the large valid journal');
    }
    assert.ok(await restored.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    assert.deepEqual(errors, []); assert.deepEqual(missing, []);
    assert.ok(requests.every(r => r.method === 'GET' && new URL(r.url).origin === new URL(base).origin), 'synthetic notes never become network writes or remote reads');
    await recipient.close();
    console.log(`PASS large ${route}/${kind}: ${steps.length}×2000-unit raw open/reload, actual>${256 * 1024}B export, preview/cancel/explicit local-wins merge, bounded re-export and invalid/oversize preservation; synthetic data only`);
  }
} finally { await browser.close(); }
