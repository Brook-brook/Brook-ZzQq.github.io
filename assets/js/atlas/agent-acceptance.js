import { acceptanceCheckers, validateAcceptanceRegistry, runAcceptanceSuite, validateAcceptanceReport } from './acceptance-models.js';
import { validateToolCatalog } from './tool-models.js';

const root = document.querySelector('[data-agent-acceptance]');
if (root) {
  const get = id => root.querySelector(`#${id}`);
  const make = (tag, text) => { const node = document.createElement(tag); if (text !== undefined) node.textContent = text; return node; };
  const states = { completed: '脚本标为完成', failed: '校验后停止', budget_exhausted: '预算耗尽', insufficient: '目录覆盖不足', cancelled: '取消' };
  const names = { all: '全部判例', normal: '正常与恢复', guard: '预期边界停止', fault: '明确故障注入' };
  const verdict = accepted => accepted ? '接受' : '拒绝';
  const fraction = (count, total) => total ? `${count} / ${total}` : '—';
  let registry, catalog, report;
  const matches = () => report && get('acceptance-group').value === report.group;
  function feedback(text, error = false) { get('acceptance-status').textContent = text; get('acceptance-status').dataset.error = String(error); }
  function showCase() {
    const row = report.results.find(item => item.id === get('acceptance-case').value);
    const definition = registry.cases.find(item => item.id === row.id), { run, claim } = row.record;
    get('acceptance-case-title').textContent = definition.title;
    get('acceptance-reference').textContent = `作者参考：${definition.reference === 'accept' ? '应接受' : '应拒绝'}。${definition.fault === 'none' ? '实际脚本运行，无记录副本改动。' : '明确故障注入：先真实运行，再改动公开记录副本。'}`;
    get('acceptance-case-why').textContent = definition.why;
    const counters = get('acceptance-counters'); counters.replaceChildren();
    for (const [label, value] of [['记录状态', states[run.status]], ['脚本提议', `${run.counters.decisions} / ${run.settings.max_decisions}`],
      ['派发尝试', `${run.counters.dispatch_attempts} / ${run.settings.max_dispatches}`], ['成功计算', run.counters.dispatch_succeeded],
      ['接纳回执', run.counters.receipts_accepted], ['拒绝回执', run.counters.receipts_rejected]]) {
      const item = make('div'); item.append(make('dt', label), make('dd', String(value))); counters.append(item);
    }
    const verdicts = get('acceptance-verdicts'); verdicts.replaceChildren();
    for (const checker of acceptanceCheckers) {
      const item = make('p'); item.append(make('span', checker.title), make('strong', verdict(row.inspection.decisions[checker.id]))); verdicts.append(item);
    }
    const checks = get('acceptance-checks'); checks.replaceChildren();
    for (const [layer, title] of [['contract', '调用与数值检查'], ['task', '任务边界检查']]) {
      const section = make('section'), list = make('ul'); section.append(make('h3', title));
      for (const result of row.inspection.checks[layer]) {
        const item = make('li'); item.dataset.passed = String(result.passed);
        item.append(make('strong', `${result.passed ? '通过' : '不通过'} · ${result.title}`), make('p', result.detail)); list.append(item);
      }
      section.append(list); checks.append(section);
    }
    get('acceptance-claim').textContent = JSON.stringify(claim, null, 2);
    get('acceptance-answer').textContent = run.answer || '没有最终说明；已发生的观察保留在记录中。';
    const trace = get('acceptance-trace'); trace.replaceChildren();
    for (const event of run.trace) { const item = make('li'); item.append(make('strong', event.event), make('p', event.detail)); trace.append(item); }
    get('acceptance-trace-summary').textContent = `实际事件（${run.trace.length}）；故障注入不改写原轨迹`;
    get('acceptance-record').textContent = JSON.stringify(row, null, 2);
  }
  function showReport() {
    get('acceptance-results').hidden = false; get('acceptance-jump').hidden = false;
    const accepts = report.summary[0].accept_reference_count, rejects = report.summary[0].reject_reference_count;
    get('acceptance-run-scope').textContent = `${names[report.group]}，实际运行${report.results.length}例；作者参考${accepts}例应接受、${rejects}例应拒绝。下面比较检查器，不是比较三个Agent或模型。`;
    const metrics = get('acceptance-metrics'); metrics.replaceChildren();
    for (const checker of acceptanceCheckers) {
      const result = report.summary.find(item => item.id === checker.id), item = make('section'), values = make('dl');
      item.dataset.checker = checker.id; item.append(make('h3', checker.title), make('p', checker.scope));
      for (const [title, text] of [['与参考一致', fraction(result.correct, result.total)],
        ['误放行 / 应拒绝', fraction(result.false_accept, result.reject_reference_count)],
        ['误拒绝 / 应接受', fraction(result.false_reject, result.accept_reference_count)]]) {
        const value = make('div'); value.append(make('dt', title), make('dd', text)); values.append(value);
      }
      item.append(values); metrics.append(item);
    }
    const select = get('acceptance-case'), rows = get('acceptance-rows'); select.replaceChildren(); rows.replaceChildren();
    for (const result of report.results) {
      const definition = registry.cases.find(item => item.id === result.id), option = make('option', definition.title), row = make('tr'), title = make('th', definition.title);
      option.value = result.id; select.append(option); title.scope = 'row'; row.append(title, make('td', definition.reference === 'accept' ? '应接受' : '应拒绝'));
      for (const checker of acceptanceCheckers) row.append(make('td', verdict(result.inspection.decisions[checker.id])));
      rows.append(row);
    }
    showCase(); get('acceptance-export').disabled = !matches();
  }
  get('acceptance-run').addEventListener('click', () => {
    try {
      const next = runAcceptanceSuite(registry, catalog, get('acceptance-group').value);
      validateAcceptanceReport(next); report = next; showReport();
      feedback(`已运行${report.results.length}个公开情景，显示${names[report.group]}结果。选择一例查看证据；没有调用模型或保存学习记录。`);
    } catch (error) { get('acceptance-export').disabled = true; feedback(`未生成新结果：${error.message} 原结果保留。`, true); }
  });
  get('acceptance-group').addEventListener('change', () => {
    get('acceptance-export').disabled = !matches();
    feedback(report ? matches() ? `当前选择与已运行的${names[report.group]}一致。` : `选择已改变；仍显示上次${names[report.group]}结果。点击“运行这组判例”后才更新。` : '尚未运行；点击“运行这组判例”开始。');
  });
  get('acceptance-case').addEventListener('change', showCase);
  for (const [link, destination] of [['acceptance-jump', 'acceptance-results-title'], ['acceptance-case-jump', 'acceptance-case-title'], ['acceptance-return', 'acceptance-case']]) {
    get(link).addEventListener('click', event => { event.preventDefault(); get(destination).focus(); get(destination).scrollIntoView({ block: 'start' }); });
  }
  get('acceptance-export').addEventListener('click', () => {
    if (!matches()) { get('acceptance-export').disabled = true; feedback('分组已改变，请重新运行后再导出。', true); return; }
    try {
      validateAcceptanceReport(report);
      const url = URL.createObjectURL(new Blob([JSON.stringify(report, null, 2) + '\n'], { type: 'application/json' }));
      const link = make('a'); link.href = url; link.download = 'brooks-agent-acceptance.json'; link.hidden = true;
      document.body.append(link); link.click(); link.remove(); setTimeout(() => URL.revokeObjectURL(url), 1000);
      feedback(`已下载${names[report.group]}的完整公开JSON；结果仍保留在本页。`);
    } catch (error) { feedback(`报告未导出：${error.message}`, true); }
  });
  try {
    const parse = attribute => {
      const text = root.querySelector(`[${attribute}]`).textContent;
      if (text.length > 256 * 1024) throw new Error('公开输入过大');
      return JSON.parse(text);
    };
    registry = validateAcceptanceRegistry(parse('data-acceptance-registry'));
    catalog = parse('data-acceptance-catalog'); validateToolCatalog(catalog);
    get('acceptance-controls').disabled = false;
  } catch { feedback('公开判例或目录未通过检查，交互未启用；下方定义、来源与教程仍可阅读。', true); }
}
