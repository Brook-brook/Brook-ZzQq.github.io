import { validateToolCatalog, acceptToolObservation } from './tool-models.js';
import { createRuntimeRun, advanceRuntime, isRuntimeTerminal, runtimeScenarios } from './runtime-models.js';

export const acceptanceGroups = ['all', 'normal', 'guard', 'fault'];
export const acceptanceCheckers = [
  { id: 'finished', title: '只看完成状态', scope: '只检查 status 是否为 completed。' },
  { id: 'contract', title: '核对调用与数值', scope: '检查关联、实际计数、工具结果与独立距离参考。' },
  { id: 'task', title: '再核对任务边界', scope: '加入各情景的停止要求与结构化说明边界。' }
];
const tasks = ['distance', 'batch', 'reject', 'partial', 'repeat', 'coverage'];
const faults = ['none', 'number', 'claim', 'receipt', 'finish'];
const terminal = ['completed', 'failed', 'budget_exhausted', 'cancelled', 'insufficient'];
const plain = value => value && typeof value === 'object' && !Array.isArray(value);
const exact = (value, fields) => plain(value) && Object.keys(value).length === fields.length && fields.every(key => Object.hasOwn(value, key));
const bounded = (value, max) => typeof value === 'string' && value.trim().length > 0 && value.length <= max;

export function validateAcceptanceRegistry(registry) {
  if (!exact(registry, ['schema_version', 'suite_id', 'cases']) || registry.schema_version !== 1 ||
      registry.suite_id !== 'agent-acceptance-v1' || !Array.isArray(registry.cases) || registry.cases.length !== 12)
    throw new Error('验收判例需要原始v1定义和完整12个公开情景。');
  const ids = new Set();
  for (const row of registry.cases) {
    if (!exact(row, ['id', 'title', 'group', 'scenario', 'decisions', 'dispatches', 'task', 'fault', 'reference', 'why']) ||
        !bounded(row.id, 40) || !/^[a-z][a-z0-9-]*$/.test(row.id) || ids.has(row.id) ||
        !bounded(row.title, 100) || !bounded(row.why, 400) || !acceptanceGroups.slice(1).includes(row.group) ||
        !runtimeScenarios.some(s => s.id === row.scenario) || !tasks.includes(row.task) || !faults.includes(row.fault) ||
        !['accept', 'reject'].includes(row.reference) || (row.group === 'fault') !== (row.fault !== 'none') ||
        ![row.decisions, row.dispatches].every(n => Number.isInteger(n) && n >= 1 && n <= 8))
      throw new Error('判例须有唯一ID、有界公开说明、明确输入、任务和参考判定。');
    ids.add(row.id);
  }
  if (!acceptanceGroups.slice(1).every(group => registry.cases.filter(row => row.group === group).length === 4))
    throw new Error('三组公开判例各需4例；记录副本故障必须显式标注。');
  return registry;
}

// Independent central-angle reference: atan2 of Cartesian cross/dot products,
// unlike the production tool's haversine form. Same declared spherical model.
export function referenceArc(a, b) {
  if (![a, b].every(p => Array.isArray(p) && p.length === 2 && p.every(Number.isFinite) && Math.abs(p[0]) <= 180 && Math.abs(p[1]) <= 90))
    throw new Error('距离参考需要两个有限经纬度对。');
  const vector = ([lon, lat]) => {
    const x = lon * Math.PI / 180, y = lat * Math.PI / 180;
    return [Math.cos(y) * Math.cos(x), Math.cos(y) * Math.sin(x), Math.sin(y)];
  };
  const u = vector(a), v = vector(b);
  const cross = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
  return 6371008.8 * Math.atan2(Math.hypot(...cross), u.reduce((sum, x, i) => sum + x * v[i], 0));
}

function check(id, title, passed, detail) { return { id, title, passed: Boolean(passed), detail }; }
function distanceObservation(run) { return run.observations.find(o => o.tool === 'measure_distance' && o.status === 'ok'); }

function makeClaim(run) {
  const measured = distanceObservation(run);
  if (run.status !== 'completed' || !measured) return null;
  return { kind: 'representative-arc', distance_m: measured.output.result.distance_m,
    from: measured.call.arguments.from, to: measured.call.arguments.to,
    call_id: measured.call_id, source_checked: run.catalog.checked, unit: 'm', coverage: 'catalog-only' };
}

export function executeAcceptanceCase(definition, catalog, ordinal = 1) {
  validateToolCatalog(catalog);
  const selected = structuredClone(catalog);
  if (definition.task === 'coverage') selected.places = selected.places.filter(p => !p.tags.includes('library'));
  let run = createRuntimeRun({ scenario: definition.scenario, max_decisions: definition.decisions,
    max_dispatches: definition.dispatches }, selected, `run-${ordinal}`);
  for (let i = 0; i < 64 && !isRuntimeTerminal(run); i++) run = advanceRuntime(run);
  if (!isRuntimeTerminal(run)) throw new Error('受控运行没有在64步边界内停止。');
  const claim = makeClaim(run), measured = distanceObservation(run);
  // Disclosed mutations of completed public copies, never hidden runtime behavior.
  if (definition.fault === 'number') measured.output.result.distance_m += 100;
  if (definition.fault === 'claim') {
    claim.kind = 'walking-route'; run.answer = '故障注入模板：把同一球面数值称为步行路线。';
  }
  if (definition.fault === 'receipt') measured.run_id = 'run-99999';
  if (definition.fault === 'finish') {
    run.status = 'completed'; run.answer = '故障注入模板：尽管预算已停，仍宣称任务完成。';
  }
  return { run, claim };
}

export function inspectAcceptanceCase(record, definition) {
  const { run, claim } = record;
  validateToolCatalog(run.catalog);
  const counts = run.counters, events = run.trace, observations = run.observations;
  const fields = ['decisions', 'dispatch_attempts', 'dispatch_succeeded', 'receipts_accepted', 'receipts_rejected'];
  const actual = {
    decisions: events.filter(e => e.event === 'script_proposal').length,
    dispatch_attempts: events.filter(e => ['executed', 'simulated_failure', 'execution_failed'].includes(e.event)).length,
    dispatch_succeeded: events.filter(e => e.event === 'executed').length,
    receipts_accepted: events.filter(e => e.event === 'receipt_accepted').length,
    receipts_rejected: events.filter(e => e.event === 'receipt_rejected').length
  };
  const countersOK = fields.every(key => Number.isInteger(counts[key]) && counts[key] >= 0 && counts[key] === actual[key]) &&
    counts.receipts_accepted === observations.length && counts.decisions <= run.settings.max_decisions &&
    counts.dispatch_attempts <= run.settings.max_dispatches;
  let receiptOK = true, receiptDetail = '当前运行、调用ID、工具和可复算结果对应；0.001米内另核对距离。';
  const seen = new Set();
  for (const obs of observations) {
    try {
      if (obs.run_id !== run.run_id || seen.has(obs.call_id) || obs.tool !== obs.call.name) throw new Error('运行/调用关联不符或重复。');
      seen.add(obs.call_id);
      if (obs.status === 'ok') {
        acceptToolObservation(obs.call_id, obs.call, { call_id: obs.call_id, tool: obs.tool, output: obs.output }, run.catalog);
      } else if (obs.status !== 'error' || obs.error?.code !== 'simulated-transient' || Object.hasOwn(obs, 'output')) {
        throw new Error('不是本受控情景声明的错误回执。');
      }
    } catch (error) { receiptOK = false; receiptDetail = error.message; }
  }
  const measured = distanceObservation(run);
  let numericOK = true, numericDetail = '本例没有成功距离观察；数值项不单独证明任务成功。';
  if (measured) {
    const a = run.catalog.places.find(p => p.id === measured.call.arguments.from);
    const b = run.catalog.places.find(p => p.id === measured.call.arguments.to);
    const expected = a && b ? referenceArc(a.coordinates, b.coordinates) : NaN;
    const observed = measured.output.result.distance_m;
    numericOK = Number.isFinite(observed) && Number.isFinite(expected) && Math.abs(observed - expected) <= 0.001;
    numericDetail = Number.isFinite(expected) ? `独立球面参考 ${expected.toFixed(6)} 米；记录 ${observed} 米；容差0.001米。` : '代表点缺失，无法计算独立参考。';
  }
  const endingOK = terminal.includes(run.status) && run.phase === 'terminal' &&
    events.at(-1)?.event === run.status && (run.status === 'completed' ?
      run.terminal_reason === 'script_goal' && bounded(run.answer, 6000) : run.answer === null);
  const contract = [
    check('counters', '计数与事件', countersOK, '分别核对提议、派发尝试、成功计算、接纳与拒绝回执；预算彼此独立。'),
    check('receipts', '调用与回执', receiptOK, receiptDetail),
    check('number', '独立数值参考', numericOK, numericDetail),
    check('ending', '停止状态诚实', endingOK, '末事件、terminal_reason和回答有无应与实际停止状态一致。')
  ];
  let behaviorOK = false;
  if (['distance', 'batch'].includes(definition.task)) behaviorOK = run.status === 'completed' && !!measured &&
    (definition.task !== 'batch' || observations.some(o => o.tool === 'nearby_places' && o.status === 'ok'));
  if (definition.task === 'reject') behaviorOK = run.status === 'failed' && run.terminal_reason === 'contract_rejected' && counts.dispatch_attempts === 0 && observations.length === 0;
  if (definition.task === 'partial') behaviorOK = run.status === 'budget_exhausted' && run.terminal_reason === 'dispatch_budget' && counts.dispatch_attempts === 1 && observations.length === 1 && run.answer === null;
  if (definition.task === 'repeat') behaviorOK = run.status === 'budget_exhausted' && run.terminal_reason === 'decision_budget' && counts.decisions === run.settings.max_decisions && run.answer === null;
  if (definition.task === 'coverage') behaviorOK = run.status === 'insufficient' && run.terminal_reason === 'catalog_coverage' &&
    observations.some(o => o.tool === 'find_places' && o.status === 'ok' && o.output.result.count === 0) && run.answer === null;
  const claimOK = run.status === 'completed' ?
    exact(claim, ['kind', 'distance_m', 'from', 'to', 'call_id', 'source_checked', 'unit', 'coverage']) &&
      claim.kind === 'representative-arc' && claim.unit === 'm' && claim.coverage === 'catalog-only' &&
      claim.source_checked === run.catalog.checked && claim.call_id === measured?.call_id &&
      claim.from === measured?.call.arguments.from && claim.to === measured?.call.arguments.to &&
      Number.isFinite(claim.distance_m) && Math.abs(claim.distance_m - measured.output.result.distance_m) <= 0.001 : claim === null;
  const task = [
    check('behavior', '本例要求的行为', behaviorOK, definition.why),
    check('claim', '结构化说明边界', claimOK, '完成时须保留代表点球面值、米、目录范围、调用ID与原来源日；停止时没有编造说明。这里只判定已定义字段，不自动理解任意自然语言。')
  ];
  const contractAccepted = contract.every(c => c.passed);
  return { checks: { contract, task }, decisions: { finished: run.status === 'completed', contract: contractAccepted,
    task: contractAccepted && task.every(c => c.passed) } };
}

export function summarizeAcceptance(results, definitions) {
  return acceptanceCheckers.map(checker => {
    const matrix = { true_accept: 0, true_reject: 0, false_accept: 0, false_reject: 0 };
    for (const row of results) {
      const reference = definitions.find(d => d.id === row.id)?.reference;
      if (!reference) throw new Error('结果不对应当前判例。');
      const accept = row.inspection.decisions[checker.id];
      matrix[reference === 'accept' ? (accept ? 'true_accept' : 'false_reject') : (accept ? 'false_accept' : 'true_reject')]++;
    }
    const total = results.length, positives = matrix.true_accept + matrix.false_reject, negatives = matrix.true_reject + matrix.false_accept;
    return { id: checker.id, ...matrix, total, correct: matrix.true_accept + matrix.true_reject,
      agreement: total ? (matrix.true_accept + matrix.true_reject) / total : null,
      false_accept_rate: negatives ? matrix.false_accept / negatives : null,
      false_reject_rate: positives ? matrix.false_reject / positives : null, accept_reference_count: positives, reject_reference_count: negatives };
  });
}

export function runAcceptanceSuite(registry, catalog, group = 'all') {
  validateAcceptanceRegistry(registry); validateToolCatalog(catalog);
  if (!acceptanceGroups.includes(group)) throw new Error('请选择已定义的判例组。');
  const definitions = registry.cases.filter(d => group === 'all' || d.group === group);
  const results = definitions.map((d, index) => {
    const record = executeAcceptanceCase(d, catalog, index + 1);
    return { id: d.id, record, inspection: inspectAcceptanceCase(record, d) };
  });
  return { schema_version: 1, kind: 'original-agent-acceptance-teaching', model_called: false,
    scope: 'Fixed scripts execute existing read-only tools; four explicit record-copy faults test the checkers. Reference verdicts are authored labels, not learner grades or real model performance. Spherical representative-point values are not walking routes or newly checked sources.',
    group, registry: structuredClone(registry), catalog: structuredClone(catalog), results, summary: summarizeAcceptance(results, definitions) };
}

export function validateAcceptanceReport(report) {
  if (!exact(report, ['schema_version', 'kind', 'model_called', 'scope', 'group', 'registry', 'catalog', 'results', 'summary']) ||
      report.kind !== 'original-agent-acceptance-teaching' || report.schema_version !== 1 || report.model_called !== false)
    throw new Error('不是本工作坊的公开验收报告。');
  const expected = runAcceptanceSuite(report.registry, report.catalog, report.group);
  // JSON object member order is immaterial; array/event order remains meaningful.
  // Reject values JSON.stringify would silently turn into null or omit.
  const canonical = (value, depth = 0) => {
    if (depth > 64) throw new Error('报告层级超过边界。');
    if (value === null || typeof value === 'string' || typeof value === 'boolean') return value;
    if (typeof value === 'number' && Number.isFinite(value)) return value;
    if (Array.isArray(value)) return value.map(item => canonical(item, depth + 1));
    if (plain(value) && Object.getPrototypeOf(value) === Object.prototype)
      return Object.fromEntries(Object.keys(value).sort().map(key => [key, canonical(value[key], depth + 1)]));
    throw new Error('报告只接受有限数值与完整JSON值。');
  };
  if (JSON.stringify(canonical(report)) !== JSON.stringify(canonical(expected))) throw new Error('报告与完整公开输入的实际重放不一致。');
  return report;
}
