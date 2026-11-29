# Agent acceptance: inspected method sources

Actual check date2026-11-29. The current human request prioritizes AI/Agent
knowledge and learning experience. This is source-grounded tutorial work, not
automatic news summarization, a model evaluation or a claim of Brook's expertise.

| Source pinned to an inspected commit | Actual reading scope | Use and limit |
| --- | --- | --- |
| [openai/openai-agents-python](https://github.com/openai/openai-agents-python/tree/cecd9eb2152c5b1d617bacb7cedbec726cf7ab45) | docs/running_agents.md; docs/tracing.md | Final output, turn limits, runner control flow and explicit tracing/sensitive-data options. Completion is not task correctness. No SDK, model, remote tracing or new API example is executed. |
| [openai/evals](https://github.com/openai/evals/tree/8eac7a7de5215c907fbddc30efdaf316913eccdd) | docs/build-eval.md; docs/eval-templates.md | Dataset/implementation separation, sample splits/revisions, exact/JSON/template scope and labelled meta-evaluation of a judge. Old CLI examples are not copied or presented as current API instructions. |

The first commit's repository metadata dates2026-11-28; the second dates2026-04-14.
These are inspected versions, not assertions that every document paragraph was
written on those dates, nor a replacement for the old tutorials' actual check dates.
The older agent-evaluation note retains its original2026-11-13 source list and
adds a separately dated link to this new work.

## Actual license review

- Agents SDK's actual pinned LICENSE is MIT, copyright2025 OpenAI. The existing
  complete SDK notice remains at `licenses/OpenAI-Agents-SDK-LICENSE.txt`.
  No SDK code or documentation body is copied into the new project.
- Evals' actual pinned [LICENSE.md](https://github.com/openai/evals/blob/8eac7a7de5215c907fbddc30efdaf316913eccdd/LICENSE.md)
  begins with MIT, copyright2023 OpenAI, and then expressly lists dataset-specific
  licenses, including noncommercial material. Only the method documentation is
  referenced; no Evals dataset, fixture, implementation, model judge or package
  is copied, downloaded into the teaching archive or relicensed.
- All new lesson prose, case definitions, checker code and Python audit code
  are independently AI-assisted original work under the project's MIT terms.
  The pure Python campus tools are extracted from this project's existing MIT
  `assets/examples/agent_loop.py`; extraction imports no model SDK.
- The existing complete CPython3.11.18 license is included in the archive. No
  interpreter or third-party distribution is added.
- Six existing OpenStreetMap representative points remain ODbL-1.0 with attribution,
  original source URLs/OSM IDs and2026-11-02 check date. The public report repeats
  those snapshots; selecting a four-point non-library subset is an explicit
  coverage case, not a new fact about the campus. Data is not relicensed MIT.

## Original cases and numerical scope

`_data/agent_acceptance.json` declares twelve bounded developer cases. Four
normal/recovery cases execute the existing real read tools; four cases expect
specific honest stops; four execute and then mutate a public record copy in
explicitly labelled ways. None is a real production incident or inference trace.

The checkers never read `reference` to decide acceptance. References score them
afterwards. The count4/12,11/12,12/12 compares checker agreement on known developer
cases. It does not compare three Agent implementations, establish held-out
generalization, measure an LLM or grade a learner. Inapplicable denominators are
null/“—”; normal-only and fault-only groups expose these actual boundaries.

The independent distance reference uses Cartesian cross/dot `atan2` central
angle with the same declared spherical radius6371008.8m, tolerance0.001m. It is
not a different geographical accuracy claim. Original JS tool receipts are
recomputed exactly in JS. The Python audit permits1e-6m for distance-field
differences between math libraries, and does not claim arbitrary-input equivalence.
Python recomputes record fields/tools/checks but does not replay the JS proposal
loop or prove event authenticity, source freshness or arbitrary language meaning.
