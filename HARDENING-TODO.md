# Subscore — Hardening Roadmap

**Status:** Work list for the public engine-first extract. **Clusters A + B are DONE** (A = tenant authorization, verified 2026-12-17 by two independent adversarial passes + a live-Postgres ground-truth check; B = fresh-clone build, commit `731d185`). Clusters C/D/E remain the plan.

> **Correctness + fail-open fixes landed (adversarially verified).**
> Implemented and verified by two independent read-only adversarial passes (one TS, one Elixir),
> each briefed to *break* the fixes, not confirm them — both returned all-sound with only
> low/trivial residual caveats (two of which were then hardened in the same pass):
> - **C1 ✅** reload all clauses (was capped at 100) + fail closed on count mismatch + mark analysis AND contract failed on mismatch (sibling-pattern hardening).
> - **C4 ✅** verify negotiation `changedPhrases.original` is a real substring of the clause; drop hallucinated phrases.
> - **D1 ✅** enqueue first; mark `in_progress` only on success; 503 (status unchanged) on enqueue failure — fixes the Redis-down brick.
> - **C2 ✅** empty clause set after parsing → fail closed (`:no_extractable_text`), never score 0 → "low" → completed.
> - **D5 ✅** mark `completed` only after the final write is confirmed `{:ok}`; nil row → `{:error, :analysis_not_found}`.
> - **E1 (null half) ✅** incomparable/non-finite scores → `reject` + non-zero exit (was silent approve + exit 0); `Number.isFinite` guard.
>
> **No `node`/`mix` in the authoring env** — `tsc --noEmit` / `npm test` / `mix test` are the operator's remaining local gate.
> **OPEN DECISIONS (operator-owned forks — deliberately NOT built this session):**
> - **C3** — divergent adjusted-scoring across the two backends: *make consistent* vs *declare TS canonical + make Elixir honest* (strip the dead `adjusted_*`/`rule_hits`/comment, or document LLM-only). Pairs with aligning the empty-contract definition (TS empty→50/medium vs Elixir now fail-closed).
> - **D2/D3/D4** — async-lifecycle state machine (idempotent retry, cancel state-reset, crash-resume) + the atomic compare-and-set that closes D1's widened double-enqueue race: *wire real recovery* vs *delete the unbacked "crash recovery/resume-replay" moduledoc claims + add the small "relax 409 when no live job" recovery*.
> - **E2/E3** — eval engine: *implement against the real orchestrator* vs *relabel the suite as scaffolding in the README* (E1 now makes running behavior honest regardless).
**Produced:** 2026-12-17 by an independent cross-model review: a GPT-family (Codex) pass, then a
5-agent verification that traced each claim end-to-end against the real code paths (read-only). Every
item below was **confirmed** against the actual code — not inferred from a single line.
**Code is source of truth:** re-check each `file:line` anchor before you fix — line numbers drift.

---

## The shape

**19 findings, all confirmed (0 refuted, 0 partial). Severity: 1 critical, 8 high, 10 medium.**

Two root causes dominate:

1. **Authorization enforced at authentication, not at the data/query layer.** Admin and job endpoints
   trust a role or a bare ID without scoping the query by organization — tenant isolation leaks.
   (Cluster A)
2. **Declared-but-unwired machinery.** Per-phase checkpoints and the eval harness are written and
   advertised in moduledocs/README, but their *readers* are called only from tests — so retries re-run
   from scratch and the eval commands greenwash. (Clusters D, E)

Plus a fresh-clone build that can't stand up (Cluster B — **now fixed, `731d185`**) and a scoring path that
silently truncates (Cluster C).

Both are standard hardening concerns — enforce tenant isolation at the data layer, and don't let
declared-but-unwired machinery advertise capabilities it lacks. Fixing them applies those standards to a
first build.

## Suggested sequence

1. ~~**Build first (Cluster B)**~~ — **DONE** (`731d185`): fresh-clone migrations apply cleanly on Postgres 16; `tsc --noEmit` CI gate added. A fresh clone now stands up.
2. ~~**Critical + high authz (Cluster A)**~~ — **DONE** — the tenant-isolation leak, closed at the data/query layer across both backends.
3. **Eval honesty (Cluster E)** — fail closed; the README implies a working harness.
4. **Scoring + recovery (Clusters C, D)** — correctness, then reliability.

---

## Cluster A — Tenant authorization  ·  ✅ DONE (2026-12-17)

**Resolution — org-scoped-only tenancy (decision Q1), enforced at the data/query layer across both backends;
the Elixir drawing domain fixed not trimmed (decision Q2).** Cluster A turned out to be the whole
tenant-isolation class, larger than A1–A4: the deep map + two independent adversarial passes surfaced the
extra items under "Found during implementation" below, all fixed. **Verified by** a live-Postgres ground-truth
check of the raw-SQL admin queries (org A sees only its own rows; avg 90s, not the A+B 60s; a control run
proves the scope is load-bearing) + a 4-dimension adversarial workflow (hunt + independent verify) + a second
adversarial pass over the fixes (invariant upheld, no surviving/new cross-tenant or auth bypass). `tsc` /
`npm test` / `mix test` are run locally.

### A1 — [CRITICAL] Admin endpoints return data across ALL organizations  ·  ✅ DONE
> **Resolved:** every admin handler (9, not the roadmap's 6) is org-scoped at the query layer via the
> `analysis → contract → organizationId` chain; the three `$queryRaw` blocks in `getAnalytics` and the raw
> avg in `getSystemStats` were JOIN-rewritten with `AND ...organization_id = ${orgId}`. Decision Q1:
> org-scoped only, no platform-admin tier (if ever needed, add a `users.isPlatformAdmin` capability signup
> can never set). Verified against live Postgres; covered by `tenant-isolation.test.ts`.

Public `POST /api/auth/signup` makes the new user `role: "admin"` (`backend/src/api/auth/authController.ts:99-107`),
and the admin router (`backend/src/api/admin/routes.ts:33-34`) gates on `requireAdmin`, which checks only
`role === "admin"` (`backend/src/middleware/auth.ts:111`) — no org/global distinction (there is no super-admin
tier; role is only `"admin" | "member"`, `schema.prisma:45`). The admin queries carry **no `organizationId`
filter**: `listAllClauses` (`adminController.ts:160-208`) full-text searches *every* tenant's clause text;
`getClauseDetail:231`, `listAllAnalyses:487`, `getSystemStats`, `listFeedback`, `getRecentErrors` are all
global. End-to-end: sign up → admin → `GET /api/admin/clauses?search=<term>` → every org's confidential
contract clause text, titles, GC/project names, and user emails. No ID knowledge needed.
**Fix:** scope every admin query by `req.user.organizationId` at the query layer (e.g. `where.analysis =
{ contract: { organizationId: req.user.organizationId } }`), or route through the existing (unused)
`requireOrgAccess` pattern (`middleware/auth.ts:126`). If platform-wide oversight is genuinely needed, add a
real super-admin capability (e.g. `users.isPlatformAdmin`) that signup can **never** set. Add a test: org A's
admin receives zero of org B's clauses/analyses.

### A2 — [HIGH] Job status/cancel/retry have no ownership check  ·  ✅ DONE
> **Resolved — at the queue service layer (the single chokepoint), not per-controller.**
> `getJobStatus`/`cancelJob`/`retryJob`/`getJobsByContract`/`getQueueMetrics` each take `organizationId` and
> treat a non-owned job as not-found (null/false/404, no 403 oracle); `retryJob` checks ownership BEFORE job
> state (no 400-vs-404 oracle); `getQueueMetrics` counts per-org (the global `*Count()` leak is gone); all
> gates fail closed on a falsy org. **Not yet auto-tested** — needs a test Redis (ioredis-mock);
> code-reviewed + second-pass-verified only.

`backend/src/api/jobs/routes.ts:13` gates only with `requireAuth`. `getStatus`/`cancel`/`retry`
(`jobsController.ts:14-37,81-107,113-140`) take `req.params.jobId` and call the queue directly;
`analysisQueue.ts` `getJobStatus:123`, `cancelJob:149`, `retryJob:172` never compare
`job.data.organizationId` to the caller. Cancel/retry are cross-tenant **state mutations** (disrupt or
re-trigger another org's analysis). Mitigation (not a fix): job IDs embed a UUID, so they're non-enumerable.
**Fix:** extract `assertJobOwnership(jobId, req.user)` — assert `job.data.organizationId ===
req.user.organizationId`, return 404 on mismatch — and call it in all three handlers. Add a cross-org test.

### A3 — [HIGH] Elixir upload accepts a foreign project_id (→ cross-tenant drawing read)  ·  ✅ DONE
> **Resolved (fixed, per decision Q2 — not trimmed):** `upload_document` gained the sibling
> `verify_project_access` guard (nil project_id = org-level doc, allowed; foreign/missing = 404);
> `list_drawing_sheets/2` and `detect_conflicts/2` now take + filter on `org_id`, and all four call sites
> pass it (no `/1` callers remain, so a stray call is a compile error). Data-layer isolation test added
> (`drawing_sheet_isolation_test.exs`); a controller ConnCase for upload/show is specced follow-up.

`backend_elixir/lib/subscore_web/controllers/substrate_controller.ex` `upload_document:163-187` writes
`project_id` straight into `create_document` with **no ownership guard** — while its four sibling actions
(`drawing_sheets:61`, `upload_drawing:80`, `index_drawings:109`, `conflicts:143`) all do
`case Projects.get_project(project_id) do %{organization_id: ^org_id} -> … ; _ -> 404`. Amplifies to a
cross-tenant READ: `Substrate.list_drawing_sheets/1` (`substrate.ex:124-129`) filters only by `project_id`
(no org), reachable via `show_document`.
**Fix:** add the same sibling guard in `upload_document` (treat nil `project_id` as "no project", skip);
independently make `list_drawing_sheets/2` take `org_id` and filter on it. Add a tenant-isolation test.

### A4 — [MEDIUM] signup grants org-admin  ·  ✅ RESOLVED BY A1
> **Resolved:** org creator = admin is normal onboarding; dangerous only because A1 treated org-admin as
> global-admin. A1's unconditional org-scoping removes that — org-admin now sees only its own org.

Root of A1's chain: org creator = `admin`. Fine on its own (normal onboarding); dangerous only because A1
treats org-admin as global-admin. Resolved by A1's data-layer scoping; see A1's super-admin note if platform
oversight is real.

---

### Found during implementation (beyond A1–A4) — all fixed

**[CRITICAL] `conversation.ts` was unauthenticated + derived org from the resource.** The conversation router
was the ONLY one with no `requireAuth`; `/chat` and `/suggestions/:analysisId` looked up the analysis by bare
id and took `organizationId` from the fetched row — an **unauthenticated** cross-tenant READ (the AI agent
answered from the victim org's clauses) and WRITE (an `AIEvent` into the victim's audit log as `anonymous`).
**Fixed:** `router.use(requireAuth)`; both handlers scope via
`findFirst({ where: { id, contract: { organizationId } } })` with org/user from the token (never the row),
404 on miss; the in-memory agent-session key is namespaced by org **and** user so no tenant — nor sibling
user in the same org — can share an agent/history. Covered by the new tests.

**[HIGH] Non-admin revision feedback was cross-tenant.** `POST /api/clauses/:id/feedback` and
`GET /api/analyses/:id/feedback-stats` (member-level, not admin) wrote/read across orgs; the service also had
an `organizationId: userId // using userId as org for now` placeholder and a `prisma.analysis.findUnique({
select: { userId }})` against a column `Analysis` does not have (a B2-class runtime crash). **Fixed:** clause
lookup scoped through `analysis.contract.organizationId`; org threaded from the caller; the bogus
`Analysis.userId` derivation and the placeholder removed. Covered by the new tests.

**[MEDIUM] 403-vs-404 existence oracle.** `analysisController` (getAnalysis / listAnalysesByContract /
listClausesByAnalysis / getClause) returned 403 for an existing other-org resource but 404 for a missing one
— an enumeration oracle. **Fixed:** cross-org now returns the resource's own 404, byte-identical to
not-found. Covered by the new tests.

**[LOW→fixed] `JWT_SECRET` had a committed default.** `authService` fell back to a hardcoded string, so a
deploy that forgot to set `JWT_SECRET` would sign/verify with a value anyone can read in this public repo — a
total auth + tenant bypass. **Fixed:** fails closed outside explicit development/test (matches
`envValidator`, which already requires `JWT_SECRET` in all envs via `server.ts`). *This reaches slightly
beyond "tenant authz" — flagged for the owner; trivially revertable if it should be its own change.*

### Residual nits (documented, not fixed — no cross-tenant consequence)
- **F2 — timing:** a cross-org read runs N+1 lookups before its 404 vs 1 for a top-level miss — a sub-ms
  side-channel drowned by network jitter; not a practical oracle.
- **F3 — `ToolExecutor.handleGetClauseDetails`** (pre-existing, unchanged file): returns a distinguishable
  "Access denied" vs "Clause not found" error *string* to the LLM for a same-user cross-analysis clause — no
  cross-org **content** is ever returned (the org check holds); existence-only signal. 1-line follow-up if wanted.

### Tested vs. specced-for-follow-up
- **Tested (DB-backed, `tenant-isolation.test.ts`):** admin org-scoping (clauses / analyses / analytics /
  stats + cross-org feedback write), non-admin revision feedback write/read, analysis/clause/contract reads
  collapse to 404, conversation chat/suggestions auth + org-scoping. Elixir drawing data-layer isolation
  (`drawing_sheet_isolation_test.exs`).
- **Specced for follow-up:** A2 jobs ownership (needs a test Redis); the Elixir controller-level
  `verify_project_access` (ConnCase); a spy-based assertion that `/chat` 404s *before* the agent runs
  (currently asserted via status only).

## Cluster B — Fresh-clone build  ·  3 high  ·  ✅ DONE (`731d185`, 2026-12-17)

**Resolution — option (b), trim to engine-only.** The construction-management domain is owned by the
separate Elixir backend; the TS Prisma schema declaring it was cross-backend drift. The original findings
are kept below for the record, each with its resolution note.

### B1 — [HIGH] Prisma migrations don't create `projects`; `migrate deploy` hard-fails  ·  ✅ DONE
> **Resolved (option b):** dropped the 13 construction models + `Contract.projectId` (kept `projectName`), removed the projects/estimates/bids/contacts routers + repositories, trimmed migration #4's `ALTER projects`, rewrote migration #5 to trigger on `contracts` only, and dropped the `start.sh` db-push fallback. **Proven:** all 5 migrations apply cleanly on a fresh Postgres 16 (20 engine tables, substrate trigger intact, 0 construction tables).
`schema.prisma` declares `Project` + ~12 sibling models (DailyLog/RFI/ChangeOrder/Estimate/Bid/Contact/…)
and `Contract.projectId`, but **no migration creates any of them**. Migration #4
(`20260301000001_add_substrate_events/migration.sql:18`) does `ALTER TABLE "projects" ADD COLUMN …` →
`relation "projects" does not exist`. (The original dev DB was stood up via `prisma db push` — the
`start.sh:12` `migrate deploy 2>/dev/null || db push` fallback masks this — so the migration history was
never coherent; this is pre-existing, not an artifact of the extract.)
**Fix (pick one):** (a) treat `schema.prisma` as source of truth and regenerate one coherent init
(`rm -rf prisma/migrations && prisma migrate dev --name init` against a shadow DB), then re-add the
substrate columns/triggers on top; **or** (b) if the construction-management domain is out of scope for the
contract-risk engine extract, drop those ~13 models + `Contract.projectId` from the schema, delete migration
#4 line 18 and the `projects`/`contracts.project_id` triggers in migration #5, and remove the
projects/estimates/bids/contacts routers from `app.ts:16-20,125-128`. Either way, drop the
`migrate deploy || db push` fallback in `start.sh` so a broken history can't hide.

### B2 — [HIGH] Schema drift: conversation.ts selects fields the Analysis model lacks  ·  ✅ DONE
> **Resolved:** org/user now route through the `contract` relation; `overallRiskLevel` with the lowercase `"high"` domain. Added a `tsc --noEmit` CI gate. While in the file, also fixed a **pre-existing C-class scoring bug** in `/suggestions`: the riskiest-clause query filtered `gte: 7` (on a 0–100 scale → nearly every clause) with no ordering → now `gte: 70` + `orderBy desc`. (`tsc` itself is run locally.)
`backend/src/api/conversation.ts:43-46` selects `Analysis.userId`/`organizationId`, and `:161-164`
selects `riskLevel` — none exist on the model (`schema.prisma:99-128` has `overallRiskLevel` and relates to
`Contract`, which carries `organizationId`/`uploadedByUserId`). A strict `tsc` build errors (hidden by the
Dockerfile's `tsc … || true` + `noEmitOnError:false`); both endpoints 500 at runtime with
`PrismaClientValidationError`.
**Fix:** route org/user through the relation (`select: { contract: { select: { organizationId: true,
uploadedByUserId: true } } }`, use `analysis.contract.organizationId`); use `overallRiskLevel` and compare
against the schema's lowercase values (`"high"`, not `"HIGH"`/`"CRITICAL"` — those never match). Add a real
CI typecheck gate (`prisma generate && tsc --noEmit`) so this can't ship green.

### B3 — [HIGH] CI references the removed frontend/ and flags the committed env templates  ·  ✅ DONE
> **Resolved:** removed the frontend steps, fixed the committed-secret grep to allow `.template`/`.example`, made install workspaces-correct (root `npm ci`), dropped the stale `builder-frontend` branch ref, and gave `test-backend` a Postgres `service` + added a `typecheck` job.
`.github/workflows/security.yml` has four hard-failing steps against the (intentionally omitted) `./frontend`
dir (`:34-36`, `:102-104`, `:110-112`, `:130-139`), and its committed-secret grep (`:122-128`,
`git ls-files | grep -E '\.env$|\.env\.'`) matches `backend/.env.template` and `backend_elixir/.env.example`
→ `exit 1` — contradicting the sibling step that *requires* those templates. Also a stale trigger ref
`builder-frontend` at `:5`.
**Fix:** delete/guard the frontend steps (`if: hashFiles('frontend/package.json') != ''`); fix the grep to
exclude `.template`/`.example`/`.sample`; drop the stale branch. (Same family, out of scope: the
`test-backend` job runs against `localhost:5432` with no Postgres service container.)

---

## Cluster C — Scoring correctness  ·  1 high · 3 medium

> **Note:** one small C-class item was already fixed during Cluster B — the `/suggestions` riskiest-clause
> query in `conversation.ts` (`gte: 7` → `gte: 70` + `orderBy`, see B2). C1–C4 below remain.

### C1 — [HIGH] TS pipeline scores only the first 100 clauses  ·  ✅ DONE (2026-12-23)
`orchestrator.ts:129-146` persists **all** parsed clauses (`createMany`, uncapped), then reloads via
`listClauses` with **no options** (`:163`) — whose default is `limit: 100` (`analysisRepository.ts:217,225`)
— and rebuilds state from that capped set (also setting `totalCount = persistedClauses.length`, discarding
the real total). Every downstream agent reads the threaded capped set. Construction subcontracts routinely
exceed 100 paragraph-clauses, so clause #101+ is persisted but never typed, never risk-scored, and excluded
from the overall score and negotiation — the engine silently under-reports risk on the large contracts that
matter most.
**Fix:** reload all clauses (`listClauses(id, { limit: items.length })` or a dedicated `listAllClauses`
that pages to exhaustion, or return IDs from `createMany` so no reload is needed); set `totalCount` from the
repo's real total; assert reloaded count === persisted count and fail/log on mismatch.

### C2 — [MEDIUM] Elixir empty-clause → score 0 → "low" (fail-open)  ·  ✅ DONE (2026-12-23)
`clause_splitter.ex:65` drops clauses `< 50` chars; `risk_assessment_agent.ex:109`
`calculate_overall_score([]) -> 0` which maps to `"low"`. Reachable: a scanned/whitespace PDF passes
`pdf_parser.ex:68`'s `byte_size > 0` guard as `{:ok, ""}`, the splitter yields `[]`, and `orchestrator.ex`
has no empty guard — it marks the analysis `"completed"`. A parse failure presents as a successfully
analyzed, LOW-risk contract. (TS defaults empty to 50/medium — the backends also disagree.)
**Fix:** guard `clauses == []` before scoring — fail/flag "no extractable text (needs OCR)", use a distinct
`unscored` state, never a numeric 0 that reads as low. Align the `<50` threshold with TS and reconsider the
hard drop for short-but-material clauses.

### C3 — [MEDIUM] Elixir never applies rule adjustments (backends diverge)  ·  ✅ RESOLVED (2026-12-23): TS declared canonical; Elixir documented LLM-only (clause.ex + risk_assessment_agent.ex comments + README scoring-authority note). Fields kept for API parity.
`risk_assessment_agent.ex:83-89` copies the raw LLM score into `adjusted_risk_score`/`level` unchanged;
there is **no** rules engine in `backend_elixir` — yet `clause.ex:66-67` carries a `# Rules engine
adjustments` comment and a `rule_hits` field that is always `[]` (surfaced empty at
`analysis_controller.ex:164`). TS does `adjusted = clamp(llm + rulesResult.riskAdjustment)`
(`riskAssessmentAgent.ts:118-122`). Same contract, divergent "adjusted" scores.
**Fix:** decide the canonical scoring definition. Either port the rules layer to Elixir (a
`Subscore.Rules.RiskDetector` returning `{risk_adjustment, rule_hits, tags}`) to match TS, or — if Elixir is
intentionally LLM-only — remove the `adjusted_*`/`rule_hits` fields and the misleading comment. Document which
backend is authoritative.

### C4 — [MEDIUM] Negotiation "exact phrases" are unverified against the clause  ·  ✅ DONE (2026-12-23)
`negotiationRecommendationService.ts:127,134` copies the model's `changedPhrases` through with only an
`|| []`; `negotiationAgent.ts:135` persists them with no check against `clause.text`. The prompt demands
"EXACT phrases" but nothing validates it. Blast radius is display/trust (the only consumer snapshots text; no
automated find-replace).
**Fix:** validate every `changedPhrases[].original` with a whitespace/quote-normalized
`clause.text.includes(original)`; drop or flag non-occurring phrases, or re-ground to the nearest span. Never
surface an `original` that isn't a verified substring.

---

## Cluster D — Async recovery / cancellation  ·  1 high · 4 medium

### D1 — [HIGH] Contract marked in_progress before enqueue → stranded (in the default demo mode)  ·  ✅ DONE (2026-12-23)
`contractController.ts:249` sets `status: "in_progress"` **then** `:253` enqueues. `addAnalysisJob` throws
when Redis is down (`analysisQueue.ts:107`) — and Redis-absent is the *explicitly supported* demo/dev mode.
The catch returns 500 with **no rollback**; the `:242` 409 re-entry guard then blocks every future attempt.
No sweeper resets stuck contracts. A reviewer who clones, skips Redis, and clicks Analyze bricks the contract.
**Fix:** enqueue first, set `in_progress` only after it resolves (the worker already sets it in
`orchestrator.ts:63-66`, so the controller write is redundant); on enqueue failure leave status unchanged and
return 503. Add a recovery path (relax the 409 when no live job exists, or an admin/self reset).

### D2 — [MEDIUM] Retry starts a fresh analysis row (orphans the prior)  ·  ⏸ DOCUMENTED (2026-12-23): honest known behavior now that resume claims are removed (D4); full idempotent-retry redesign deferred.
Queue auto-retries (`analysisQueue.ts:36-38`, `attempts: 3`); the processor calls `startAnalysis`
unchanged (`analysisWorker.ts:59`), which **unconditionally** creates a new analysis row
(`orchestrator.ts:51-60`) — no reuse. The explicit retry endpoint does the same (`:188`). Prior rows +
clauses + checkpoints accumulate orphaned.
**Fix:** make analysis idempotent per attempt — look up the latest non-terminal analysis and reuse/supersede
it. See D4 for wiring the checkpoints.

### D3 — [MEDIUM] Cancel only removes the job; leaves state stuck  ·  ✅ MITIGATED (2026-12-23): stale "in_progress" locks self-heal via the analyze re-entry guard (hasLiveJobForContract → relax 409 when no live job). Full cooperative-cancel deferred.
`cancelJob` (`analysisQueue.ts:149-159`) calls `job.remove()` with no update to `contract.status` or the
analysis row → identical unrecoverable `in_progress` lock as D1. `job.remove()` on an active job also doesn't
abort the in-flight `startAnalysis`.
**Fix:** reset durable state on cancel (add a `cancelled` status or revert to `not_started`/`failed`); use
cooperative cancellation (a flag the orchestrator checks between phases), not `job.remove()`.

### D4 — [MEDIUM] Checkpoint/resume is a facade (both backends)  ·  ✅ RESOLVED (2026-12-23): resume/crash-recovery CLAIMS removed (checkpointRepository.ts, contracts.ex, analysis_checkpoint.ex); checkpoints reframed as progress/audit snapshots. Writes kept; automated resume = future work, honestly stated.
Per-phase checkpoints are written (TS `orchestrator.ts` and Elixir `orchestrator.ex:156/167/210`), and the
moduledocs advertise "crash recovery"/"resume-replay" — but the **readers** (`checkpointRepository.findLatest`,
Elixir `Contracts.get_latest_checkpoint`) are called **only from tests**. The Elixir orchestrator is
`restart: :temporary` (`orchestrator.ex:14`), so a mid-pipeline crash is never restarted and leaves the row
`in_progress` forever.
**Fix:** either wire resume (TS: `findLatest` to resume from last completed phase; Elixir:
`restart: :transient` + resume from `get_latest_checkpoint` + a boot-time reconciler for stuck analyses), or
delete the checkpoint writes and the "crash recovery" moduledoc claims so the code stops advertising a
capability it lacks.

### D5 — [MEDIUM] Elixir marks "completed" even when the final write fails (fail-open)  ·  ✅ DONE (2026-12-23)
`orchestrator.ex:124-147`: `persist_final_results` (`:126`) return is discarded, then
`update_analysis_status("completed")` and `broadcast(:analysis_complete)` run unconditionally.
`persist_final_results` uses non-bang `Repo.update` (returns `{:error, changeset}`, doesn't raise), so the
`try/rescue` never sees it. Concrete trigger: an `escalation_level` of `"high"` fails the changeset's
`~w(none standard elevated review urgent critical)` validation (`analysis.ex:85-95`) — the write is swallowed,
the row keeps null/stale risk fields, yet is marked completed and clients get the in-memory scores.
**Fix:** `with {:ok, _} <- persist_final_results(...), {:ok, _} <- update_analysis_status(...) do
broadcast(...) else {:error, r} -> mark_failed(id, r) end`. Don't broadcast success until the write is
confirmed.

---

## Cluster E — Evaluation tooling honesty  ·  1 high · 2 medium

### E1 — [HIGH] shadow-run returns APPROVE on hollow data for ANY input  ·  ✅ DONE (null half, 2026-12-23) · engine = E2/E3 (relabel)
`shadow-run.ts`: `runAnalysisWithRuleset` is a stub returning nulls/zeros for both old and new
(`:55-79,182-183`); `compareAndRecommend`'s `? … : 0` fallback (`:85-87`) treats missing scores as zero
change; every threshold passes; `:110` returns `"approve"`; it prints a green "✓ RECOMMENDATION: APPROVE"
and exits 0 — with no TODO/warning in the output. The `: 0` fallback is a real fail-open bug that **survives**
implementing the engine (a genuine run where one ruleset scores null still approves).
**Fix:** implement `runAnalysisWithRuleset` against the real engine (ruleset-version selection already exists
in `rulesetRepository.ts`); and fix the null handling — when either score is null, fail closed to
`review`/`reject` and exit non-zero. A regression gate must never approve on incomparable data.

### E2 — [MEDIUM] backtest.ts is a stub that no-op-greens  ·  ✅ RESOLVED (2026-12-23): empty-baselines branch now exits non-zero ("nothing validated"); suite relabelled WIP scaffolding in README. Engine-wiring deferred.
`analyzeContract` (`backtest.ts:58-94`) never calls the engine (`:74` `// TODO: Implement actual analysis`),
returns a mock. Combined with E3's empty baselines, `runBacktest` hits the early return at `:240-245` and
Node exits 0 — a CI step wrapping `npm run backtest` reads green while validating nothing.
**Fix:** implement `analyzeContract` against the real orchestrator; make the empty-baselines branch exit
non-zero with a "nothing validated" message so it can't masquerade as a pass.

### E3 — [MEDIUM] Golden-contract baselines are all 0/TODO  ·  ✅ RESOLVED-by-relabel (2026-12-23): README marks the suite WIP scaffolding (fails closed, not green). Populating a real contract-001 baseline needs a local engine run — left to operator.
All four `backend/tests/golden-contracts/expected/*.json` carry `expectedOverallRiskScore: 0` + TODO range
and notes — the explicit "not analyzed" sentinel that `backtest.ts:41` skips, so the suite validates zero
contracts.
**Fix:** populate a real baseline for at least contract-001 (expected score/level + a tight ±10 range) so the
harness demonstrably runs on ≥1 contract; or, if shipping WIP, relabel the suite as scaffolding in the root
README (don't present a "benchmarking/regression" suite whose every expected output is a placeholder).

---

## Note on the README

The source is honestly marked WIP (TODO comments throughout, pending checkboxes). The gap is that **running**
the npm-wired commands greenwashes (E1/E2), and the root README's "benchmarkable risk scoring" framing is what
a skeptic will test these against. When the eval harness is fixed (Cluster E) or clearly relabelled, the
README and the running behavior line up.

### Verified residuals (2026-12-23, adversarial pass on the forks) — low, non-blocking
- **N1** (contractController 409-relax): if Redis is up at guard-entry but `getJobs` rejects mid-call, the outer catch returns **500** instead of 503. Safe (status unchanged, contract re-analyzable); status-code nicety only.
- **N2** (pre-existing, acknowledged in the D1 comment): a double-enqueue TOCTOU remains between a first request's enqueue and its status write; NOT introduced by D3/D4. Worker orchestrator sets status atomically as source of truth. Full atomic compare-and-set deferred.
- **N3** (`hasLiveJobForContract` / existing `getQueueMetrics`): `getJobs` over the live states pulls queue-globally then filters in JS — O(N) per analyze call under deep queues. Matches the existing pattern; perf/DoS consideration, not correctness.
