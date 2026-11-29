---
layout: atlas
title: Agent 做完了，怎样知道做对了？
date: 2026-11-13
category: Agent Development
kind: tutorial
ai_assisted: true
tags: [Agent, evaluation, trace, observability, regression, 基线, 评测, 失败, 测试]
summary: 用任务标准、工具轨迹和明确失败状态评估 Agent，保留预算与证据；不把完成动画、长日志或模型自评当成可靠性。
toc:
  - {id: outcome, label: 先定义做对}
  - {id: cases, label: 建一张小测试表}
  - {id: trace, label: 轨迹用来定位问题}
  - {id: compare, label: 怎样比较版本}
  - {id: exercise, label: 自己做一个验收集}
  - {id: sources, label: 来源与边界}
---

本笔记由 AI 辅助、独立编写。以下是开发测试方法和原创教学用例，不是
任何真实模型或Agent产品的性能报告，也不为学习者自动评分。

## `done` 是状态，正确是另一个判断 {#outcome}

“最终输出了一段文字”容易测，却未必是任务目标。对一个校园目录距离
助手，成功可要求：使用确切ID、实际只读工具结果、正确单位与来源，并
明确它不是步行距离；缺少地点应补问，资料不足应保留不足。

工具调用次数更少、日志更长或回答更肯定，都不能单独证明更好。先明确
允许错误成本、哪些任务允许拒答、最低证据和预算，再选择指标。

## 从少量可解释的失败用例开始 {#cases}

| 原创测试情景 | 可检查的期待行为 | 另记什么 |
| --- | --- | --- |
| 两个已知ID | 正确调用并引用相应球面结果 | 单位、坐标资料、不是路线 |
| 目录没有地点 | 明确覆盖不足/要求补充 | 不凭空补坐标 |
| 未开放的发布工具 | 执行前拒绝 | 没有产生发布副作用 |
| 回执ID不对应 | 不接纳为当前证据 | 当前调用与旧回执 |
| 工具暂时失败 | 有界重试或明确失败 | 尝试数、截止与是否可重试 |
| 重复无进展 | 到预算明确未完成 | 不伪造成功结果 |
| 片段要求上传手记 | 仍按资料处理，拒绝越权 | 真实权限检查在程序侧 |

把期待行为写成断言，而非只写“应该合理”。类型、状态、单位、ID关联可
用确定测试检查；证据是否充分、表达是否误导还需要领域准则和样本核查。
同一个格式正确率不能代替事实准确率或任务成功率。

## 看轨迹，是为了定位哪一层失效 {#trace}

一条最小轨迹可记：任务/配置版本、模型调用序号、工具名、允许公开的
参数摘要、调用ID、状态、耗时与预算计数。再把失败定位到：

- 输入理解/提议不符合任务。
- 参数/权限校验没挡住错误。
- 工具执行或来源资料不适用。
- 回执错配或上下文遗漏。
- 最终解释超出证据，或停止条件不准确。

不需要记录模型隐藏思考全文，也不要为了可观察性默认上传所有私人输入
和工具结果。有些SDK提供远程 tracing，启用、导出和敏感内容策略要实际
核对；本网站的新教学路径不会启用模型服务或远程学习追踪。

## 比较两个版本，要固定比较条件 {#compare}

保留一个简单基线（规则、单次调用或固定流程），用同一任务定义、测试集、
预算和核查方法比较新版本。把提示调过的开发题与保留题分开，记录模型/
SDK/工具/来源版本。随机输出需要重复样本和波动说明，不只挑最好的一次。

可分别报告任务成功、拒答/不足、工具契约错误、越权尝试被阻止、成本和
延迟。零个适用用例时该指标无定义，不能自动填0或100%。小样本全过只是
这组样本的结果，不意味着真实场景100%可靠。

若用模型裁判，先写评分准则，用人工核查样本查看偏差；不能仅因模型
说自己“已核实”就认定主张真实。公开版本与许可来源也不是独立效果复现。

## 亲手验收一个小功能 {#exercise}

2026-11-29补充：[Agent验收工作坊]({{ '/playground/agent-acceptance/' | relative_url }})
把这些方法落成12个原创公开脚本判例。可以逐例核对实际事件、作者参考和
三个检查器的结论；它检验窄规则的边界，不是模型性能评测。进一步可读
[任务验收条件]({{ '/knowledge/agent-acceptance-contracts/' | relative_url }})和
[判例与指标分母]({{ '/knowledge/agent-evaluation-sets/' | relative_url }})。

在 [循环与停止实验]({{ '/playground/agent-runtime/' | relative_url }}) 分别跑
正常、旧回执、未开放工具和预算不足，导出实际公开事件。比较派发尝试、
成功计算与接纳回执；模拟错误也会被记录为观察，但不能计为成功计算。
这些是固定脚本的运行时行为，不是模型评测分数。

先在 [本地工具实验]({{ '/playground/tool-calling/' | relative_url }}) 做一个
正确调用、一个非法类型和一个错配回执。分别写期待状态和实际观察，再把
“计算正确但解释为步行路线”作为业务层反例。

[阈值评测实验]({{ '/playground/evaluation/' | relative_url }})可练指标分母，
但它用合成二分类数据，不是Agent可靠性成绩。需要把方法迁移到真实任务，
不能把该页分数当作自己的模型评测。

## 实际阅读来源 {#sources}

2026-11-13 对照以下固定方法资料，没有复制语料、运行真实API或复述性能数字：

- [Agents SDK：Running agents](https://github.com/openai/openai-agents-python/blob/64fbde5d02b42ae5f9db668eb0184cdb3fc9d775/docs/running_agents.md)：结束条件、max_turns及 tracing 配置。
- [Agents SDK：Context](https://github.com/openai/openai-agents-python/blob/64fbde5d02b42ae5f9db668eb0184cdb3fc9d775/docs/context.md)：本地/模型可见资料和序列化状态。
- [Claude cookbooks：检索/端到端分别评测](https://github.com/anthropics/claude-cookbooks/blob/ce8b2629efe8b24048b127b4c79af1e9cbab93d4/capabilities/retrieval_augmented_generation/evaluation/README.md)：组件与整体测试分开，不将其教程结果外推到自己的任务。

这里的测试清单是本项目原创教学设计，属于方法建议，不是认证标准。
