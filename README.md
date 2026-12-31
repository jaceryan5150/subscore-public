# SUBSCORE — Construction Contract Risk Engine 📋

**A multi-agent engine that reads construction subcontract agreements and returns quantitative risk scores, surgical clause edits, and negotiation recommendations.**

[![TypeScript](https://img.shields.io/badge/TypeScript-5.6-blue)](https://www.typescriptlang.org/)
[![Elixir](https://img.shields.io/badge/Elixir-1.17-purple)](https://elixir-lang.org/)
[![Phoenix](https://img.shields.io/badge/Phoenix-1.7-orange)](https://www.phoenixframework.org/)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-15-blue)](https://www.postgresql.org/)

---

## What this repository is

This is the **analysis engine** behind SUBSCORE — the capability layer, not the product UI. A subcontractor uploads a contract; the engine parses it into clauses, classifies and scores each clause against rule- and LLM-based risk models, and generates minimal "surgical" edits with negotiation rationale.

The engine is implemented **twice**, on purpose:

- **`backend/`** — the original **TypeScript / Express** implementation. A five-stage multi-agent pipeline over Prisma + PostgreSQL, with a BullMQ/Redis queue for async analysis.
- **`backend_elixir/`** — a parallel **Elixir / Phoenix / OTP** implementation. The same pipeline expressed with supervised processes and an event-driven document *substrate*, trading the external queue for OTP concurrency and PostgreSQL `LISTEN/NOTIFY`.
- **`common/`** — shared TypeScript types for the contract-review state machine.

Keeping both makes the architectural evolution legible: the same domain modeled first in a request/queue idiom, then in a supervised-process idiom.

> **One deliberate divergence — scoring authority.** The rules-adjustment layer (`adjusted = clamp(llm + ruleAdjustment)`) lives only in the TypeScript backend, which is **canonical** for rule-adjusted scoring. The Elixir backend is LLM-only: its `adjusted_*` fields mirror the raw LLM score and `rule_hits` is always empty, by design. Both backends agree on the LLM score; they intentionally differ on rule adjustment rather than silently computing "adjusted" two ways.

> **Public-repository scope.** This repo is the engine. The product frontend (Next.js), internal planning and architecture docs, deployment infrastructure, full demo seed data, and proprietary client contract fixtures are intentionally omitted. What remains is the analysis core and its test suite, exercised with synthetic fixtures. See [Scope & omissions](#scope--omissions).

---

## The multi-agent pipeline

```
Upload PDF / DOCX
      ↓
[1. Parsing Agent]          Extract text, split into clauses
      ↓
[2. Clause Typing Agent]    Classify clause types (batched)
      ↓
[3. Risk Assessment Agent]  LLM + rules-based scoring (parallel)
      ↓
[4. Negotiation Agent]      Surgical edits — Safe + Stretch tiers
      ↓
[5. Summarization Agent]    Executive summary
      ↓
Risk-scored analysis with clause-level recommendations
```

Each agent is an `input → output` stage with explicit error handling. An orchestrator threads a `ContractReviewState` through the stages:

- TypeScript: `backend/src/agents/` (`orchestrator.ts`, `parsingAgent.ts`, `clauseTypingAgent.ts`, `riskAssessmentAgent.ts`, `negotiationAgent.ts`, `summarizationAgent.ts`)
- Elixir: `backend_elixir/lib/subscore/agents/` (same stages under an OTP supervision tree)

---

## Engine capabilities

- **Surgical clause recommendations** — two tiers (Safe ≈ high-acceptance, Stretch ≈ aggressive), targeting specific problematic phrases rather than rewriting clauses, each with a confidence score and the exact changed text.
- **Structured parameter extraction** — clause-specific parameter types extracted for quantitative risk scoring and dollar-exposure estimates (inspired by the Accord Project's structured-template approach).
- **Document-intelligence substrate** (`backend_elixir`) — an event-driven pipeline that ingests, extracts, entity-tags, embeds, and cross-references contract and project documents, emitting events other modules subscribe to.
- **Async analysis** — BullMQ + Redis (TS) / supervised OTP tasks (Elixir), with progress tracking, retry with backoff, and cancellation.
- **Multi-tenancy** — organization-scoped data isolation and role-based access enforced throughout the data layer.

---

## Quick start

### Prerequisites

- **Node.js** 20.x (`nvm use`), **PostgreSQL** 15+, **Redis** 7+ — for the TypeScript backend
- **Elixir** 1.17 / **Erlang/OTP** 27, **PostgreSQL** 15+ — for the Elixir backend
- An **OpenAI** and/or **Anthropic** API key for the LLM stages

### TypeScript backend (`backend/`)

```bash
npm install                        # installs the backend + common workspaces

cp backend/.env.template backend/.env   # then fill in DATABASE_URL, OPENAI_API_KEY, JWT_SECRET
cd backend
npx prisma migrate dev             # create schema
npx ts-node prisma/seed.ts         # optional: minimal demo org + users
npm run dev                        # API on http://localhost:4000
npm test                           # Jest
```

### Elixir backend (`backend_elixir/`)

```bash
cd backend_elixir
cp .env.example .env               # then fill in DATABASE_URL, SECRET_KEY_BASE, ANTHROPIC_API_KEY
mix deps.get
mix ecto.setup                     # create + migrate
mix phx.server                     # API on http://localhost:4000
mix test                           # ExUnit
```

---

## API (backend)

All requests except `/api/auth/signup` and `/api/auth/login` require a JWT: `Authorization: Bearer <token>`.

```http
POST   /api/contracts                 # Upload contract (PDF/DOCX)
GET    /api/contracts                 # List contracts (paginated)
GET    /api/contracts/:id             # Contract details
POST   /api/contracts/:id/analyze     # Start analysis → { jobId }

GET    /api/analyses/:analysisId      # Analysis details
GET    /api/analyses/:analysisId/clauses   # Clause-level results

GET    /api/jobs/:jobId               # Job status + phase progress
POST   /api/jobs/:jobId/retry         # Retry a failed job
DELETE /api/jobs/:jobId               # Cancel a running job

POST   /api/auth/signup               # Create account + organization
POST   /api/auth/login                # Obtain JWT
```

**Example — upload & analyze:**

```bash
curl -X POST http://localhost:4000/api/contracts \
  -H "Authorization: Bearer $TOKEN" \
  -F "file=@contract.pdf" \
  -F "title=Sample Subcontract Agreement" \
  -F "gcName=Example Construction LLC"
# → { "contract": { "id": "contract-123", ... } }

curl -X POST http://localhost:4000/api/contracts/contract-123/analyze \
  -H "Authorization: Bearer $TOKEN"
# → { "jobId": "analysis-contract-123-..." }
```

---

## Testing

The engine ships with unit and integration tests exercised against **synthetic** contract fixtures:

```bash
npm test          # TypeScript (Jest), from repo root or backend/
mix test          # Elixir (ExUnit), from backend_elixir/
```

Tests that depended on proprietary client documents (the drawing-extraction integration tests and their source PDFs) are omitted along with those fixtures; the substrate pipeline code they exercised remains. The synthetic contract fixtures (`backend_elixir/test/fixtures/sample_contract.pdf`, `backend/test-contract.pdf`) are generic boilerplate and are retained.

**Evaluation tooling is WIP scaffolding, not a working benchmark suite.** `backend/scripts/shadow-run.ts` (ruleset A/B comparison) and `backend/scripts/backtest.ts` + `backend/tests/golden-contracts/` (regression baselines) are scaffolding: the golden-contract baselines are placeholders and the scripts' analysis calls are not yet wired to the engine. They **fail closed** — reject / non-zero exit on incomparable or unpopulated data — rather than reporting a green pass on hollow data. Wiring them to the real orchestrator is tracked in `HARDENING-TODO.md` (Cluster E).

---

## Tech stack

| Layer | TypeScript backend | Elixir backend |
|-------|--------------------|----------------|
| **Runtime** | Node 20, Express | Elixir 1.17, Phoenix 1.7, OTP |
| **Data** | Prisma ORM, PostgreSQL 15 | Ecto, PostgreSQL 15 |
| **Async** | BullMQ + Redis | Supervised OTP tasks, PG `LISTEN/NOTIFY` |
| **LLM** | OpenAI | Anthropic / OpenAI / OpenRouter (routed) |
| **Auth** | JWT, bcrypt | Guardian JWT / Supabase, bcrypt |

Security: JWT auth, bcrypt password hashing, rate limiting, security headers, CORS validation, organization-scoped tenant isolation, input and file-type validation.

---

## Scope & omissions

This is a curated engine-first extract of a larger product. Intentionally **not** included:

- **Frontend (Next.js).** The thesis of this project is that the interface should distil *out of* the capability, not the other way around — so the capability is published first and on its own.
- **Internal docs, planning, and deployment infrastructure.** Project-specific and not part of the engine.
- **Full demo seed data and real client fixtures.** The demo seeds are reduced to a minimal fictional organization and users; proprietary client contracts and drawings are removed. Any resemblance of remaining demo data to real entities is unintended.

---

## Author

**Jace Ryan** — [jaceryan5150](https://github.com/jaceryan5150)

## License

MIT — see [LICENSE](LICENSE).

## Acknowledgments

Accord Project (structured-template inspiration) · OpenAI & Anthropic (LLM analysis) · Prisma · Phoenix / Ecto.
