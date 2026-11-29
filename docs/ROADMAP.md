# Sheasy Roadmap

**Version:** 1.0.0  
**Market:** Azerbaijan  
**Target release:** App Store + Google Play + `sheasy.app` in 13-14 weeks

## 1. Source Of Truth

This roadmap describes execution only. Detailed requirements live in dedicated documents:

| Area | Source |
|---|---|
| Product requirements | `docs/SHEASY_PRD.md` |
| API contract | `specs/api.openapi.yaml` |
| Data model | `specs/data-models.md` |
| Mobile implementation | `docs/SHEASY_FLUTTER_SPEC.md` |
| Web implementation | `docs/SHEASY_WEB_SPEC.md` |
| Brand | `docs/BRAND_GUIDELINES.md` |
| Figma brief | `docs/Design_agent_prompt.md` |
| Agent rules | `CLAUDE.md`, `.claude/agents/*.md` (active), `docs/agents/*.md` (reserve) |
| Architecture decisions | `docs/adr/*.md` |
| Security | `docs/SECURITY.md` |
| Release checklist | `docs/release-checklist.md` |

Rule: do not duplicate full specs, prompts, workflow YAML, or legal checklists in this file. Link to their source instead.

## 2. Product Scope

MVP includes:

- Mobile app for self-employed masters: auth, onboarding, services, appointments, clients, finance, settings, Free/Pro states.
- Backend API: auth, profile, services, clients, appointments, finance, subscriptions, notifications, public booking.
- Public web: SEO landing, pricing, blog, legal/support pages, public master booking pages.
- Localization: AZ first, RU and EN supported.
- Local market requirements: `+994` phone numbers, AZN, `Asia/Baku`.

Out of scope for v1.0.0:

- Salon/B2B multi-employee workflows.
- Marketplace discovery.
- Accounting integrations.
- Complex CRM automation.

## 3. Product Decisions

| Decision | Current choice |
|---|---|
| Backend | Java 21 + Spring Boot 3.3 |
| Database | PostgreSQL 16 |
| Cache/session/OTP | Redis |
| Mobile | Flutter 3.22+ |
| Mobile state | Riverpod 2 |
| Web | Next.js App Router |
| Web hosting | Vercel |
| SMS | LocalSMS.az primary, Twilio fallback |
| Payments | Local AZ acquiring; manual Pro activation as fallback |
| Pro price | 15 AZN/month or 100 AZN/year |
| OTP | 6 digits, 5 minute TTL |

Open decisions:

- Final acquiring provider.
- Final SMS contract and production sender setup.
- Exact Free/Pro limits.
- Final App Store/Google Play copy (no closed beta: R1 launches to the whole market on iOS and Android together, D-58).

## 4. Team Model

| Role | Owner type | Main scope |
|---|---|---|
| Founder / Stakeholder (Tural) | Human | product decisions, accounts, legal, banking, final approvals |
| Product Owner — Nigar | AI (main Claude Code session) | talks to the founder, backlog, coordination, acceptance |
| System Analyst — Sergei | AI (`.claude/agents/system-analyst.md`) | specs, PRD, OpenAPI, data models, acceptance criteria |
| UX/UI Designer — Aleksandra | AI (`.claude/agents/ux-ui-designer.md`) | screens, states, design tokens, prototypes, Figma review |
| Flutter Senior — Ivan / Junior — Yuri | AI (`.claude/agents/flutter-senior.md`, `flutter-junior.md`) | `apps/mobile/**` |
| Backend Senior — Rufat / Junior — Ilgar | AI (`.claude/agents/backend-senior.md`, `backend-junior.md`) | `apps/backend/**` |
| QA — Idrak | AI (`.claude/agents/qa.md`) | tests, regression, acceptance verification |
| DevOps — Qabil | AI (`.claude/agents/devops.md`) | CI/CD, Docker, environments, deploy |
| Security Reviewer — Leyla | AI (`.claude/agents/security-reviewer.md`) | auth, PII, payments, mobile storage, secrets, dependencies, release privacy review |
| Release Manager | AI, reserve (`docs/agents/release-manager.md`) | store/web release artifacts |
| Web Engineer — Fidan | AI (`.claude/agents/web-engineer.md`) | `apps/web/**` |

The process and when to activate reserve roles are defined in `CLAUDE.md`.

## 5. Workflow

1. Product Owner turns the founder request into a backlog item; System Analyst updates or confirms the relevant spec.
2. Backlog item in `docs/product/backlog.md` gets a spec link, acceptance criteria, and definition of done.
3. Engineer implements one bounded issue in one branch.
4. QA adds or updates tests.
5. Security review runs for auth, PII, payments, public booking, or release-sensitive changes.
6. Founder reviews PR and approves merge.
7. Dev deploy happens from `develop`; staging/prod use release branches and approvals.

Hard rule: implementation follows specs. If spec and implementation disagree, fix the spec first or open a spec issue.

## 6. Phase Plan

### Phase 0 - Foundation, Week 1

Goal: make the repo executable for agents and unblock long external tracks.

Deliverables:

- Monorepo structure created.
- Docs, specs, ADRs, agent prompts, issue templates, PR template, CODEOWNERS in place.
- Local Postgres/Redis defined through Docker Compose.
- Initial OpenAPI auth stub.
- Designer search started.
- Apple Developer, Google Play, Firebase, Sentry, OpenAI, Cloudflare, Vercel accounts started or planned.
- Bank/acquiring and SMS provider conversations started.

Founder tasks:

- Decide GitHub org/repo ownership.
- Register or prepare Apple/Google accounts.
- Start acquiring and SMS provider conversations.
- Choose designer or design contractor.
- Register domain and DNS ownership.

### Phase 1 - Backend MVP, Weeks 2-4

Goal: working backend API for Free MVP.

Deliverables:

- Spring Boot scaffold in `apps/backend`.
- Flyway initial schema.
- Auth: register, verify OTP, login, refresh, forgot/reset password.
- JWT, bcrypt, Redis refresh tokens, OTP rate limits.
- CRUD: profile, services, clients, appointments.
- Finance summary and transaction endpoints.
- OpenAPI generation/diff in CI.
- Backend integration tests with Testcontainers.
- Dev deployment target.

Exit criteria:

- `api-dev.sheasy.app` or local equivalent serves auth and core CRUD.
- Critical auth tests pass.
- No raw PII, OTP, password, or JWT in logs.

### Phase 2 - Mobile MVP + Web MVP, Weeks 3-7

Goal: usable Free product on mobile and public web shell.

Mobile deliverables:

- Flutter project scaffold in `apps/mobile`.
- Feature-first structure, Riverpod, Dio, Hive, secure storage, go_router, l10n.
- Light/dark theme from design tokens.
- Auth/onboarding.
- Home, Calendar, appointment create/edit.
- Clients, services, finance, settings.
- Free SHEASY tap flow.
- Offline-friendly cache.
- Widget tests for key screens.

Web deliverables:

- Next.js project scaffold in `apps/web`.
- AZ/RU/EN routing and messages.
- Landing, pricing, blog shell, legal, support.
- Public master page shell.
- SEO metadata, sitemap, robots, hreflang, JSON-LD.
- Playwright smoke tests and Lighthouse CI.

Exit criteria:

- Mobile Free flow runs on a test device/simulator.
- `dev.sheasy.app` or local preview serves landing, pricing, blog, legal/support, and master page shell.

### Phase 3 - Pro Features + Integrations, Weeks 6-9

Goal: monetize and close high-value workflows.

Deliverables:

- Voice appointment endpoint and mobile voice widget.
- Whisper integration through backend.
- FCM device registration.
- Reminder jobs for 24h and 1h notifications.
- Public booking API and web form integration.
- Subscription model and Pro activation.
- Local acquiring integration or manual activation fallback.
- Pro analytics and paywall states.

Exit criteria:

- Master can receive a booking from web.
- Pro feature gates work consistently.
- Payment path or manual activation fallback is documented and tested.

### Phase 4 - Hardening, Weeks 9-11

Goal: remove launch blockers.

Deliverables:

- Full regression backend/mobile/web.
- Security review for auth, payments, public booking, PII, logging.
- Load test for auth, appointments, public booking.
- Mobile retry/offline/token-expiry scenarios.
- Web Lighthouse and indexability checks.
- Structured data validation.
- Privacy Policy, Terms, Data Safety, App Privacy Details aligned.

Exit criteria:

- No open P0/P1 bugs.
- Release checklist is materially complete.
- Store privacy forms match actual data handling.

### Phase 5 - Release, Weeks 11-14

Goal: publish mobile apps and production web.

Deliverables:

- `release/v1.0.0` branch and artifacts.
- iOS TestFlight RC and Android Internal Track RC — only for the team's release-candidate check, not a beta stage (D-58); Google Play closed-test rule for new personal accounts — Q-65.
- Production backend deploy by manual approval.
- Vercel production deploy to `sheasy.app`.
- Store screenshots and descriptions in AZ/RU/EN.
- App Store and Google Play submissions.
- Sitemap submitted to Google Search Console and Yandex Webmaster.
- 48h post-approval monitoring.

Exit criteria:

- Web is live.
- App submissions are approved or rejection fixes are tracked.
- Sentry and early review monitoring are active.

## 7. First Execution Queue

Immediate repo tasks:

1. Replace draft docs with final source documents.
2. Keep `docs/ROADMAP.md` concise and link out to source files.
3. Scaffold backend project in `apps/backend`.
4. Implement auth OpenAPI and backend skeleton together.
5. Add CI only after each app scaffold exists.
6. Prepare first issues: auth, data model, backend scaffold, mobile scaffold, web scaffold.

External tasks:

1. Start acquiring provider conversations.
2. Start SMS provider conversations.
3. Confirm Apple/Google developer account ownership.
4. Start designer hiring and share `docs/Design_agent_prompt.md`.
5. Confirm `sheasy.app` DNS ownership.

## 8. Risk Register

| Risk | Probability | Impact | Mitigation |
|---|---:|---:|---|
| Local acquiring is delayed | High | High | Start in Phase 0; support manual Pro activation fallback |
| SMS provider instability | Medium | High | Provider abstraction; LocalSMS primary, Twilio fallback |
| App Store/Play privacy rejection | Medium | High | Privacy docs and delete account flow before submission |
| AZ/RU mixed voice quality is weak | Medium | Medium | Test with 20-50 real phrases; require manual confirmation |
| Design delivery slips | Medium | Medium | Start designer in Phase 0; build backend/web shell in parallel |
| Figma-code drift | High | Medium | Design tokens, golden tests, visual regression |
| API-backend drift | Medium | High | OpenAPI generation and diff in CI |
| Pro breaks Free flow | Medium | High | Feature flags and Free/Pro regression tests |
| SEO indexation is slow | Medium | Medium | Sitemap, hreflang, canonical, GSC/Yandex submit |
| Founder overload | High | High | Strict MVP scope; move new ideas to backlog |

## 9. Quality Metrics

| Area | Target |
|---|---|
| Backend critical coverage | >= 80% for auth, payments, appointments |
| Mobile coverage | >= 60% overall, key screen widget tests |
| Web | Component tests plus Playwright smoke |
| CI duration | <= 10 minutes for normal PR |
| Web Lighthouse | Performance >= 95, SEO 100, Accessibility >= 95 |
| Core Web Vitals | LCP < 2.5s, INP < 200ms, CLS < 0.1 |
| Crash-free sessions | >= 99.5% |
| Release readiness | 100% release checklist before submit |

