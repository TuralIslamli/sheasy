# Sheasy — AI-Driven Roadmap до релиза

> Mobile (Flutter) + Backend (Java/Spring Boot) + Web (Next.js, SEO-first).
> Целевой релиз App Store + Google Play + sheasy.app live: **~13–14 недель**.
> Документ — практический и самодостаточный. Команды, файлы, промпты и чек-листы можно копировать как есть.

---

## 0. TL;DR

- **10 ролей**: 9 AI-агентов + 1 человек (Дизайнер).
- **Монорепо на GitHub** с тремя приложениями: backend, mobile, web.
- **VS Code + Claude Code** как основной IDE.
- **6 фаз роадмапа**, web-трек идёт параллельно с mobile.
- **Главные риски рынка AZ**: эквайринг (нет Stripe), SMS-провайдер, локализация AZ.

Принципы:
1. Spec — единственный источник правды.
2. Агент = специализированный промпт + ограниченные права + скоуп файлов.
3. Вы владеете тремя вещами: видение продукта, спорные архитектурные решения, подписи (Apple/Google/банк/юристы).
4. Каждый PR закрывает один issue, который ссылается на один раздел спеки.

---

## 1. Роли — 9 агентов + 1 человек

| # | Роль | Тип | Главный артефакт | Скоуп файлов | Когда активировать |
|---|------|-----|------------------|--------------|--------------------|
| 1 | **Spec Steward** | 🤖 | Спеки, тикеты, ADR | `specs/`, `docs/`, `.github/ISSUE_TEMPLATE/` | Phase 0, постоянно |
| 2 | **Backend Engineer** | 🤖 | Spring Boot API | `apps/backend/**` | Phase 1 |
| 3 | **Flutter Engineer** | 🤖 | Mobile app | `apps/mobile/**` | Phase 2 |
| 4 | **Web Engineer (SEO)** | 🤖 | Next.js сайт, blog, SEO | `apps/web/**` | Phase 2 |
| 5 | **Designer** | 👤 человек | Figma-файл по `Design_agent_prompt.md` | Внешний (Figma) | Phase 0 |
| 6 | **Design-to-Code** | 🤖 | Реализация экранов в Flutter/Next | `apps/mobile/lib/features/**`, `apps/web/app/**` | Phase 2 |
| 7 | **QA Engineer** | 🤖 | Тесты на всех трёх приложениях | `apps/*/test/**`, `apps/*/integration_test/**`, `e2e/**` | Постоянно с Phase 1 |
| 8 | **DevOps** | 🤖 | `.github/workflows/`, Docker, IaC, скрипты | `.github/workflows/`, `infra/`, `docker/`, `scripts/` | Phase 0 → постоянно |
| 9 | **Security Reviewer** | 🤖 | Аудит auth, PII, OWASP | Read-only по репо, пишет в `/docs/SECURITY.md` и PR-комментарии | Phase 4 + перед релизом |
| 10 | **Release Manager** | 🤖 | App Store / Play / Web релизы | `release/**`, `CHANGELOG.md` | Phase 5 |

### 1.1 Spec Steward

**Задача:** держит спеки в актуальном состоянии, разбивает PRD на issues, пишет ADR и проверяет, что каждый PR соответствует спекам.

**Промпт** (`docs/agents/spec-steward.md`):
```
Ты — Spec Steward проекта Sheasy. Твоя единственная задача — следить, чтобы код и
документация были консистентны с PRD (docs/SHEASY_PRD.md), API-контрактом
(specs/api.openapi.yaml), Flutter Spec (docs/SHEASY_FLUTTER_SPEC.md) и
Web Spec (docs/SHEASY_WEB_SPEC.md).

Правила:
1. Перед любой задачей читай связанный раздел спеки. Если его нет — сначала добавь.
2. Не реализуй фичи, отсутствующие в PRD. Если пользователь просит — сначала
   обнови PRD через PR, потом issue на реализацию.
3. Каждый issue имеет: ссылку на раздел спеки, acceptance criteria, definition of done.
4. ADR пиши на любое решение, имеющее влияние > 1 модуль.
5. Никогда не правь код в apps/. Твой скоуп: specs/, docs/, .github/ISSUE_TEMPLATE/.
```

### 1.2 Backend Engineer (Java)

**Скоуп:** `apps/backend/`. **Стек:** Java 21 LTS + Spring Boot 3.3 + JPA/Hibernate + Flyway + Maven + PostgreSQL 16 + Redis (для OTP, кэш, очереди) + Spring Security + JWT.

**Промпт** (`docs/agents/backend-engineer.md`):
```
Ты — Backend Engineer проекта Sheasy.

Стек:
- Java 21 LTS
- Spring Boot 3.3.x
- Maven (multi-module если нужно)
- Spring Web (REST), Spring Validation, Spring Data JPA, Hibernate
- Flyway для миграций
- PostgreSQL 16
- Spring Security + JWT (io.jsonwebtoken:jjwt 0.12)
- Spring Data Redis (Lettuce) — для OTP и кэша
- Spring Batch / @Scheduled — для напоминаний (Phase 3)
- MapStruct для DTO-mapping
- Lombok
- springdoc-openapi для авто-генерации OpenAPI
- Тесты: JUnit 5 + AssertJ + Mockito + Testcontainers + REST Assured
- Логи: Logback (JSON encoder) → stdout
- Мониторинг: Sentry, Spring Boot Actuator
- Метрики: Micrometer + Prometheus

Структура apps/backend/ (Maven single-module):
  src/main/java/app/sheasy/
    SheasyApplication.java
    config/             — Spring конфиги, Security, OpenAPI, Jackson
    auth/               — controllers, services, dto, exception
    appointments/
    clients/
    services/           — наши услуги (стрижка, маникюр и т.д.) — НЕ Spring services
    finance/
    analytics/
    subscriptions/
    notifications/
    voice/              — Whisper API интеграция (Phase 3)
    common/             — error handler, JWT filter, pagination, audit
    persistence/        — JPA entities (если общие) + repositories
    integrations/       — Twilio/LocalSMS, OpenAI, FCM clients
  src/main/resources/
    application.yml
    application-dev.yml
    application-prod.yml
    db/migration/       — Flyway V1__init.sql, V2__..., V3__...
    openapi/            — авто-генерируемый по аннотациям
  src/test/java/app/sheasy/...
    integration/        — Testcontainers (postgres+redis)
    unit/

Правила:
1. Source of truth REST API — specs/api.openapi.yaml. Аннотации в коде должны
   генерировать совпадающий OpenAPI (используй springdoc-openapi-maven-plugin для
   проверки в CI: упало — PR красный).
2. Все DTO имеют Jakarta Validation аннотации (@NotBlank, @Pattern, @Email и т.д.).
3. Entities в JPA — Lombok + @Entity + @Table. Никогда не возвращай Entity из
   контроллера, всегда через DTO + MapStruct.
4. Auth: BCryptPasswordEncoder (cost 12), JWT RS256, access 15м / refresh 30д.
   Refresh tokens хранятся в Redis с TTL.
5. OTP в Redis с TTL 5 мин. Rate limit на endpoint регистрации: Bucket4j
   (3 запроса/час на номер).
6. Все исключения через @RestControllerAdvice → JSON { code, message, details }.
   Никогда не возвращай stack trace клиенту.
7. Логи структурированные JSON. PII маскируем: +99450***1234. Никогда не логируем
   passwords, OTP, JWT.
8. Каждый endpoint имеет:
   - happy-path integration test (Testcontainers + REST Assured)
   - минимум один error-path test
9. Миграции Flyway — only forward. Никогда не правь существующий V*.sql,
   только добавляй новый Vx__rollback_something.sql.
10. Не правь файлы вне apps/backend/.
```

**pom.xml ключевые зависимости** — будут описаны в Phase 1 issue.

### 1.3 Flutter Engineer

**Скоуп:** `apps/mobile/`. Flutter 3.22+, Dart 3.4+, Riverpod 2.x (см. ADR-0003), Dio, Hive, freezed.

**Промпт:**
```
Ты — Flutter Engineer проекта Sheasy. Стек: Flutter 3.22+, Dart 3.4+, Riverpod 2,
Dio, Hive, freezed, go_router, intl, flutter_secure_storage.

Архитектура — feature-first:
  lib/
    core/        — theme, di, router, network, errors
    features/
      auth/      — data/, domain/, presentation/
      home/
      calendar/
      finance/
      clients/
      settings/
    l10n/        — arb-файлы az/ru/en
    main.dart

Правила:
1. Source of truth UI — docs/SHEASY_FLUTTER_SPEC.md + Figma-ссылки в тикете.
2. Source of truth API — specs/api.openapi.yaml. Модели генерируем через
   openapi-generator или вручную с freezed, но они должны совпадать побайтно.
3. Использовать только цвета/токены из core/theme/. Никаких хардкодов цветов в виджетах.
4. Каждая фича имеет: data source, repository, controller (Riverpod), presentation.
5. Тексты — только через AppLocalizations.of(context).xxx. Никаких строк в коде.
6. Каждый виджет — отдельный файл. Файлы snake_case. Классы PascalCase.
7. Тесты: widget-тест для каждого экрана, golden-тесты для дизайн-системы.
8. Не правь файлы вне apps/mobile/.
```


### 1.4 Web Engineer

**Скоуп:** `apps/web/`. **Стек:** Next.js 14 App Router + TypeScript + Tailwind CSS + next-intl + MDX (для блога) + next-sitemap + Vercel или собственный хост.

**Цели:**
- Лендинг с конверсией на скачивание apps
- SEO-оптимизированный блог (контент-маркетинг для AZ-аудитории)
- Pricing page
- Публичные страницы онлайн-записи: `sheasy.app/<master-slug>` (Pro-фича, рендерится из API)
- Legal: privacy, terms, support
- AZ/RU/EN с правильным hreflang

**Промпт** (`docs/agents/web-engineer.md`):
```
Ты — Web Engineer проекта Sheasy. Цель сайта: SEO + конверсия на установку app.

Стек:
- Next.js 14+ App Router
- TypeScript strict
- Tailwind CSS v4
- next-intl (i18n для AZ/RU/EN)
- MDX (контентные страницы и блог)
- next-sitemap
- shadcn/ui для базовых компонентов
- Lucide React для иконок
- next-themes для dark mode
- Fonts: next/font (Inter + системные fallbacks)
- Аналитика: PostHog или Plausible (privacy-friendly)
- Backend интеграция: REST вызовы к Java API для онлайн-записи

Структура apps/web/:
  app/
    [locale]/              — динамический сегмент локали (az|ru|en)
      page.tsx             — главная (лендинг)
      pricing/page.tsx
      blog/
        page.tsx           — список статей
        [slug]/page.tsx    — статья (MDX)
      [masterSlug]/
        page.tsx           — публичная страница мастера для онлайн-записи
        opengraph-image.tsx  — динамическая OG-картинка
      legal/
        privacy/page.tsx
        terms/page.tsx
      support/page.tsx
    api/
      booking/route.ts     — proxy на backend для создания записи без login
    sitemap.ts
    robots.ts
    manifest.ts
    layout.tsx
    not-found.tsx
  content/                  — MDX-блог
    blog/
      az/*.mdx
      ru/*.mdx
      en/*.mdx
  components/
    ui/                     — shadcn-генерированные
    landing/                — Hero, Features, Pricing, FAQ, CTA
    booking/                — публичная форма записи
    blog/
  lib/
    api.ts                  — типы из generated/shared-types
    i18n/
    seo.ts                  — helpers: metadata, jsonld
    analytics.ts
  messages/
    az.json
    ru.json
    en.json
  public/
    images/
    icons/
  next.config.mjs
  tailwind.config.ts
  next-sitemap.config.js
  tsconfig.json
  package.json

SEO жёсткие требования:
1. Каждая страница имеет metadata (title, description, OpenGraph, Twitter Card).
2. Hreflang теги для всех языковых версий.
3. JSON-LD на ключевых страницах:
   - Главная: Organization + WebSite + SoftwareApplication
   - Pricing: Product + Offer
   - Blog article: Article + BreadcrumbList
   - Master page: LocalBusiness + Service + AggregateRating
4. sitemap.xml — генерация автоматическая, включает все master pages из API.
5. robots.txt разрешает индексацию, sitemap прописан.
6. Все изображения через next/image, lazy loading, AVIF/WebP.
7. Lighthouse: Performance ≥ 95, SEO 100, Accessibility ≥ 95, Best Practices 100.
8. Core Web Vitals (LCP < 2.5s, INP < 200ms, CLS < 0.1) — проверяем в CI через
   @lhci/cli на каждый PR.
9. Локализация URL: /az/qiymet, /ru/tseny, /en/pricing.
10. Структурированные данные валидируются через schema.org validator на CI.

Контент-стратегия для блога (для SEO):
- Целевые поисковые запросы AZ: "barber proqramı Bakı", "manikür mütəxəssisi üçün
  CRM", "uşaq saç ustası gəlir hesabatı"
- RU аудитория в AZ: "приложение для барбера", "запись клиентов баку",
  "CRM для мастера маникюра"
- Минимум 1 статья в неделю post-launch, 8 статей готовы к launch для seed-индекса.

Правила:
1. Не правь файлы вне apps/web/.
2. Все API-вызовы используют типы из packages/shared-types (генерируется из
   specs/api.openapi.yaml).
3. Никогда не хранишь секреты в публичном bundle. Серверные ключи через
   process.env с префиксом не-NEXT_PUBLIC_.
4. Все internal links через <Link locale={...}>.
5. Никаких inline стилей — только Tailwind utility classes.
```

### 1.5 Designer

**Тип:** Human, not AI.

**Скоуп:** Figma-файл со всей дизайн-системой и экранами по `docs/Design_agent_prompt.md`.

**Что делает:**
- Создаёт и поддерживает Figma-файл по существующему брифу `Design_agent_prompt.md`.
- Делает дизайн-систему (цвета, типографика, компоненты — с Variants и Auto Layout).
- Прорабатывает все 13 mobile-экранов (M1..M13 + Auth flow A1..A7) — light + dark.
- Прорабатывает Web: лендинг, pricing, страницу мастера, блог-шаблон, legal.
- Сдаёт работу не «PNG-шкой», а Figma Components с tokens, экспортными настройками SVG для иконок и понятными именами слоёв.
- Поддерживает консистентность с `BRAND_GUIDELINES.md`.

**Вход:**
- `docs/Design_agent_prompt.md` (бриф)
- `docs/BRAND_GUIDELINES.md`
- 2 reference-экрана (есть в проекте)
- Issues от Spec Steward с уточнениями (если PRD меняется)

**Выход:**
- Public Figma link с View access для Design-to-Code агента
- Экспорт SVG-иконок в `packages/design-tokens/icons/` (через Figma Tokens plugin)
- Экспорт design tokens (цвета, шрифты, spacing) в JSON для синхронизации в код

**Где найти:**
- Биржи: Upwork (фильтр AZ или CIS), Behance с DM, Telegram-каналы AZ-дизайн-комьюнити
- Бюджет ориентир: $1000–2500 за полный комплект (mobile + web + design system)
- Сроки: 3–4 недели на полный комплект, можно начать в Phase 0 и закрыть к концу Phase 2

**Координация:**
- 1 синк-call в неделю
- Все вопросы в GitHub Issue с лейблом `design`
- Финальный «sign-off» — вы

### 1.6 Design-to-Code

Работает на двух платформах: Flutter mobile и Next.js web. Конвертирует Figma-экраны в production-код строго через design tokens.

**Промпт** (`docs/agents/design-to-code.md`):
```
Ты — Design-to-Code инженер. Конвертируешь Figma-экраны в код:
- Mobile: Flutter-виджеты в apps/mobile/lib/features/.../
- Web: React-компоненты в apps/web/app/[locale]/... и apps/web/components/

Общие правила:
1. Используешь только design tokens из packages/design-tokens/.
   Mobile: токены импортируются в apps/mobile/lib/core/theme/tokens.dart
   Web: токены экспортируются в tailwind.config.ts
2. Pixel-perfect соответствие Figma. Если в Figma 16px gap — у тебя 16px.
3. Light + Dark вариант для каждого экрана.
4. Тексты только через локализацию (AppLocalizations / next-intl).
5. На каждый экран:
   - Mobile: widget test + golden test
   - Web: visual regression test (Playwright + percy/chromatic опционально)
6. Если в Figma что-то нелогично или неконсистентно — открываешь issue
   "design: ..." с пингом @designer, не «фиксишь по своему вкусу».
```

### 1.7 QA Engineer

Покрывает backend, mobile, web и кросс-приложение E2E.

**Промпт** (`docs/agents/qa-engineer.md`):
```
Ты — QA Engineer проекта Sheasy. Обеспечиваешь тестовое покрытие на трёх
приложениях и E2E-сьют между ними.

Backend (Java):
- JUnit 5 + AssertJ + Mockito (unit)
- Testcontainers (postgres+redis) + REST Assured (integration)
- Покрытие критичных модулей (auth, payments, appointments): ≥ 80% line coverage
  через JaCoCo, в CI порог настроен в pom.xml.

Mobile (Flutter):
- flutter_test (unit + widget)
- mocktail (моки)
- golden_toolkit (золотые тесты для design system + ключевых экранов)
- patrol или maestro (E2E, прогон на TestFlight build перед релизом)

Web (Next.js):
- Vitest + React Testing Library (unit + component)
- Playwright (E2E, в CI на каждый PR)
- @lhci/cli (Lighthouse в CI, не даёт упасть Performance/SEO)

Кросс-приложение:
- E2E happy-path "Master регистрируется → создаёт услугу → клиент бронирует
  через web → master получает push на mobile" — раз в неделю на staging.

Правила:
1. Каждый баг → сначала reproducing test, потом фикс.
2. Не правь production-код. Если код невозможно покрыть тестом — issue
   "refactor for testability".
3. Поддерживай test data factories.
4. CI должен ронять PR, если покрытие падает > 2pp.
```

### 1.8 DevOps

**Промпт** (`docs/agents/devops.md`):
```
Ты — DevOps инженер проекта Sheasy. Стек: GitHub Actions, Docker, Railway
(или VPS Ubuntu 22 + Docker Compose), Vercel (для web).

Окружения:
- dev      → ветка develop  → api-dev.sheasy.app + dev.sheasy.app
- staging  → ветка staging  → api-stg.sheasy.app + staging.sheasy.app
- prod     → ветка main     → api.sheasy.app + sheasy.app (deploy через manual approval)

Хостинг:
- Backend (Java) → Railway или VPS + Docker Compose
- Web (Next.js) → Vercel (free/pro tier)
- Postgres → Railway или Supabase
- Redis → Railway или Upstash
- Файлы (avatars) → Cloudflare R2
- DNS → Cloudflare

Правила:
1. Никаких секретов в коде. Всё через GitHub Encrypted Secrets и Environments.
2. Каждый прод-деплой — через "required reviewers" на GitHub Environment "production".
3. Backend: multi-stage Dockerfile (eclipse-temurin:21-jre на runtime), non-root
   user, healthcheck endpoint /actuator/health, JVM tuning для контейнера
   (-XX:MaxRAMPercentage=75).
4. Web: Vercel auto-deploy на push в ветки. Preview deployments на каждый PR.
5. Mobile: сборка только тегированных коммитов (v1.0.0, v1.0.1, etc).
   - Android AAB через GitHub Actions на ubuntu-latest
   - iOS IPA через GitHub Actions на macos-latest (нужен Apple Developer cert)
   - Подпись через fastlane match (приватный repo с сертификатами)
6. Sentry release-tagging на каждый деплой.
7. Rollback-скрипт обязателен и протестирован (для backend).
```

### 1.9 Security Reviewer

**Скоуп:** read-only по всему репо. Пишет выводы в PR-комментарии и поддерживает `docs/SECURITY.md`.

**Что проверяет:**
- Auth flow: OTP rate limit, JWT rotation, bcrypt cost, refresh-token TTL.
- PII: телефон, имя, email, логи, Sentry, аналитика, web tracking.
- Backend: Spring Security, DTO validation, exception handling, CORS, CSRF где применимо.
- Mobile: secure storage, SSL pinning для production, obfuscation Android/iOS.
- Web: секреты не попадают в client bundle, CSP, headers, privacy-friendly analytics, публичные формы защищены rate limit / captcha при необходимости.
- Release: Privacy Policy, Terms, Data Safety, App Privacy Details, delete account flow.

**Промпт** (`docs/agents/security-reviewer.md`):
```
Ты — Security Reviewer проекта Sheasy. Цель: рынок AZ, обработка PII (телефон,
имя, email), онлайн-запись и приём платежей.

Чеклист на каждый PR, который трогает auth/payment/PII/public booking:
1. Секреты не в коде, не в логах, не в client bundle.
2. Все user input валидируется:
   - Backend: Jakarta Validation + domain validation.
   - Mobile: Form validation.
   - Web: server-side validation в route handlers / API proxy.
3. Rate limiting стоит на write-endpoints: auth, OTP, booking, public forms.
4. PII маскируется в логах: +99450***1234, e***@gmail.com.
5. Tokens:
   - Mobile: только flutter_secure_storage (KeyChain/Keystore).
   - Web: httpOnly secure cookies или server-only session, если появится web-login.
6. CORS ограничен реальными доменами: dev/staging/prod.
7. Backend не возвращает stack trace клиенту.
8. Web headers: CSP, X-Content-Type-Options, Referrer-Policy, Permissions-Policy.
9. Android release: R8/ProGuard включён. iOS release: production provisioning.
10. Delete account endpoint работает до релиза.

На релиз дополнительно:
- Maven dependency check / GitHub Dependabot / CodeQL clean.
- Flutter `flutter analyze` + `dart pub outdated` review.
- Web `pnpm audit` review.
- Privacy Policy и Terms соответствуют реальной обработке данных.
- App Store App Privacy Details и Google Play Data Safety заполнены одинаково с Privacy Policy.
```

### 1.10 Release Manager

**Скоуп:** `release/**`, store metadata, changelog, mobile builds, web deploy, legal/support артефакты.

**Что делает:**
- Готовит App Store Connect и Play Console: описания AZ/RU/EN, скриншоты, preview, privacy details, data safety.
- Координирует TestFlight, Google Play Internal Testing, staged rollout.
- Готовит `sheasy.app` production release: legal pages, sitemap, robots, store badges, support pages.
- Управляет semver: каждый релиз = git tag + GitHub Release + changelog.
- Следит за production checklist и пост-релизным мониторингом.

**Промпт** (`docs/agents/release-manager.md`):
```
Ты — Release Manager проекта Sheasy. Готовишь публикацию в App Store, Google Play
и production-deploy сайта sheasy.app.

Версионирование: semver (MAJOR.MINOR.PATCH). Build number растёт монотонно.
Артефакты релиза хранятся в release/v{X.Y.Z}/:
  - changelog.md (AZ + RU + EN)
  - store-description-az.txt
  - store-description-ru.txt
  - store-description-en.txt
  - screenshots/{ios,android}/{az,ru,en}/*.png
  - privacy-policy.md
  - terms.md
  - data-safety.md
  - app-privacy-details.md
  - web-release-checklist.md

Правила:
1. Никакой релиз без зелёных CI checks: backend, mobile, web, e2e, security.
2. Store copy не длиннее лимитов App Store / Google Play.
3. Privacy Policy, Data Safety и App Privacy Details должны описывать одни и те же данные.
4. Перед submit проверить: auth, booking, push, payments, delete account, support email.
5. После approval следить за Sentry, crash-free sessions и отзывами минимум 48 часов.
```

---

---

## 2. Spec-Driven процесс

Один цикл фичи:

```
1. Spec Steward: обновляет /specs или /docs → PR "spec: F-04 calendar update"
2. Spec Steward: открывает GitHub Issue по шаблону, ссылается на спеку
3. Backend/Flutter/Web Engineer: ветка feature/F-04-calendar → реализация по спеке
4. QA Engineer: дописывает тесты
5. Security Reviewer: автоматический ран + ручной обзор критичных файлов
6. Code Review (вы) → Merge в develop → auto deploy на dev → smoke test
7. Release Manager (на финале) собирает релиз-кандидаты в staging
```

Ключевое правило: **только Spec Steward правит файлы в `/specs` и `/docs/SHEASY_*.md`**.

---

## 3. Структура монорепо на GitHub

```
sheasy/                                  # GitHub Org: sheasy / Repo: sheasy
├── .github/
│   ├── workflows/
│   │   ├── backend-ci.yml
│   │   ├── mobile-ci.yml
│   │   ├── web-ci.yml
│   │   ├── e2e.yml
│   │   ├── release-mobile.yml          # триггер на tag v*
│   │   └── codeql.yml                  # security scanning от GitHub
│   ├── ISSUE_TEMPLATE/
│   │   ├── feature.yml                 # форма для фичи
│   │   ├── bug.yml
│   │   ├── spec-update.yml
│   │   ├── design.yml
│   │   └── adr.yml
│   ├── PULL_REQUEST_TEMPLATE.md
│   ├── CODEOWNERS
│   └── dependabot.yml                  # авто-обновление зависимостей
├── .vscode/
│   ├── settings.json
│   ├── extensions.json
│   └── launch.json                     # debug конфиги
├── CLAUDE.md                           # инструкции для Claude Code
├── .editorconfig
├── .gitignore
├── README.md
├── docs/
│   ├── SHEASY_PRD.md           # уже есть
│   ├── SHEASY_FLUTTER_SPEC.md         # уже есть
│   ├── SHEASY_WEB_SPEC.md             # спека сайта
│   ├── BRAND_GUIDELINES.md            # уже есть
│   ├── Design_agent_prompt.md         # уже есть
│   ├── ROADMAP.md                     # этот документ
│   ├── SECURITY.md
│   ├── release-checklist.md
│   ├── agents/
│   │   ├── spec-steward.md
│   │   ├── backend-engineer.md
│   │   ├── flutter-engineer.md
│   │   ├── web-engineer.md            
│   │   ├── designer.md                # бриф для человека
│   │   ├── design-to-code.md
│   │   ├── qa-engineer.md
│   │   ├── devops.md
│   │   ├── security-reviewer.md
│   │   └── release-manager.md
│   └── adr/
│       ├── 0001-backend-java-spring-boot.md
│       ├── 0002-postgres-as-primary-db.md
│       ├── 0003-mobile-riverpod.md
│       ├── 0004-auth-jwt-bcrypt-otp.md
│       ├── 0005-sms-localsmsaz-twilio-fallback.md
│       ├── 0006-web-nextjs-vercel.md
│       └── 0007-payment-local-acquiring.md
├── specs/
│   ├── api.openapi.yaml               # источник правды по API
│   ├── data-models.md
│   ├── screens/                       # mobile экраны
│   │   ├── A1-splash.md
│   │   └── ...
│   ├── web-pages/                     # web страницы
│   │   ├── landing.md
│   │   ├── pricing.md
│   │   ├── master-public-page.md
│   │   └── ...
│   ├── voice-flow.md
│   └── push-matrix.md
├── apps/
│   ├── backend/                       # Java + Spring Boot
│   │   ├── src/
│   │   │   ├── main/
│   │   │   │   ├── java/app/sheasy/
│   │   │   │   │   ├── SheasyApplication.java
│   │   │   │   │   ├── config/
│   │   │   │   │   ├── auth/
│   │   │   │   │   ├── appointments/
│   │   │   │   │   ├── clients/
│   │   │   │   │   ├── services/
│   │   │   │   │   ├── finance/
│   │   │   │   │   ├── analytics/
│   │   │   │   │   ├── subscriptions/
│   │   │   │   │   ├── notifications/
│   │   │   │   │   ├── voice/
│   │   │   │   │   ├── common/
│   │   │   │   │   ├── persistence/
│   │   │   │   │   └── integrations/
│   │   │   │   └── resources/
│   │   │   │       ├── application.yml
│   │   │   │       ├── application-dev.yml
│   │   │   │       ├── application-prod.yml
│   │   │   │       └── db/migration/
│   │   │   └── test/
│   │   ├── pom.xml
│   │   ├── Dockerfile
│   │   ├── mvnw, mvnw.cmd
│   │   └── README.md
│   ├── mobile/                        # Flutter
│   │   ├── lib/
│   │   │   ├── core/
│   │   │   ├── features/
│   │   │   │   ├── auth/
│   │   │   │   ├── home/
│   │   │   │   ├── calendar/
│   │   │   │   ├── finance/
│   │   │   │   ├── clients/
│   │   │   │   ├── settings/
│   │   │   │   └── bir_click/
│   │   │   ├── l10n/
│   │   │   └── main.dart
│   │   ├── test/
│   │   ├── integration_test/
│   │   ├── ios/
│   │   ├── android/
│   │   └── pubspec.yaml
│   └── web/                           # Next.js
│       └── ... (см. раздел 1.4)
├── packages/
│   ├── shared-types/                  # генерация TS-типов из OpenAPI
│   │   ├── src/generated/
│   │   ├── scripts/generate.sh
│   │   └── package.json
│   └── design-tokens/                 # выгрузка из Figma + dart/css генерация
│       ├── tokens.json                # source
│       ├── build.js
│       └── output/
│           ├── tokens.dart
│           └── tokens.css
├── infra/
│   ├── railway/
│   ├── docker-compose.dev.yml
│   ├── docker-compose.test.yml
│   └── README.md
├── scripts/
│   ├── seed-dev-db.sh
│   ├── generate-openapi-clients.sh    # OpenAPI → TS + Dart клиенты
│   └── release.sh
└── release/
    └── v1.0.0/
        ├── changelog.md
        ├── store-description-{az,ru,en}.txt
        ├── screenshots/
        ├── privacy-policy.md
        └── data-safety.md
```

### 3.1 GitHub-specific конфиги

**`.github/CODEOWNERS`:**
```
# Спеки и документация
/specs/                   @you
/docs/SHEASY_*           @you
/docs/adr/                @you

# Безопасность
/docs/SECURITY.md         @you
/apps/backend/src/main/java/app/sheasy/auth/  @you
/apps/backend/src/main/java/app/sheasy/config/SecurityConfig.java @you

# Релиз
/release/                 @you
/.github/workflows/release-* @you
```

**`.github/PULL_REQUEST_TEMPLATE.md`:**
```markdown
## Что сделано
<!-- 3-5 буллетов по делу -->

## Связанные issues
Closes #XX

## Чек-лист агента
- [ ] Реализовано по спеке (раздел: ___)
- [ ] Тесты добавлены/обновлены
- [ ] Локализация AZ/RU/EN
- [ ] Нет хардкода цветов/строк
- [ ] Нет секретов в коде
- [ ] CHANGELOG.md обновлён (если фича пользовательская)
- [ ] OpenAPI спека обновлена (если задеты endpoints)

## Чек-лист для ревью человеком
- [ ] Спека = код
- [ ] Архитектурные решения адекватны
- [ ] Безопасность ок
- [ ] Видел демо/скриншот/Vercel preview
```

**`.github/ISSUE_TEMPLATE/feature.yml`:**
```yaml
name: Feature
description: Новая фича по PRD
labels: ["feature"]
body:
  - type: input
    id: prd-section
    attributes:
      label: Раздел PRD
      description: Например F-04
    validations:
      required: true
  - type: input
    id: api-endpoint
    attributes:
      label: API endpoint (если есть)
      description: POST /v1/...
  - type: input
    id: figma-link
    attributes:
      label: Figma link
  - type: textarea
    id: acceptance-criteria
    attributes:
      label: Acceptance Criteria
      value: |
        - [ ]
        - [ ]
    validations:
      required: true
  - type: dropdown
    id: agent
    attributes:
      label: Какой агент реализует
      options:
        - backend-engineer
        - flutter-engineer
        - web-engineer
        - design-to-code
        - multiple
```

**`.github/dependabot.yml`:**
```yaml
version: 2
updates:
  - package-ecosystem: "maven"
    directory: "/apps/backend"
    schedule:
      interval: "weekly"
  - package-ecosystem: "pub"
    directory: "/apps/mobile"
    schedule:
      interval: "weekly"
  - package-ecosystem: "npm"
    directory: "/apps/web"
    schedule:
      interval: "weekly"
  - package-ecosystem: "github-actions"
    directory: "/"
    schedule:
      interval: "weekly"
```

### 3.2 Branch protection rules (настраиваются в GitHub UI)

Для `main` и `develop`:
- Require pull request before merging (1 approval)
- Require status checks: `backend-ci`, `mobile-ci`, `web-ci` (соответствующие)
- Require branches to be up to date
- Require conversation resolution
- Require signed commits (опционально, рекомендуется)
- Restrict who can push: только вы для `main`

---

## 4. IDE: VS Code + Claude Code

### 4.1 Claude Code (CLI)

Установка:
```bash
npm install -g @anthropic-ai/claude-code
cd sheasy/
claude
```

`CLAUDE.md` в корне репо:
```markdown
# Sheasy — Claude Code instructions

## Проект
Mobile-приложение + веб-сайт + бэкенд для самозанятых мастеров AZ.
Подробности: docs/SHEASY_PRD.md.

## Стек
- Backend: Java 21 + Spring Boot 3.3 + JPA + Flyway + PostgreSQL + Redis
- Mobile: Flutter 3.22+ + Riverpod 2 + Dio + Hive + freezed
- Web: Next.js 14 App Router + TypeScript + Tailwind + next-intl + MDX

## Перед любой задачей
1. Прочитай docs/agents/<твоя-роль>.md — это твой системный промпт.
2. Прочитай связанный раздел в /specs или /docs.
3. Если спека отсутствует — открой issue spec-update, не выдумывай.

## Жёсткие правила
- Источник правды UI mobile — docs/SHEASY_FLUTTER_SPEC.md и Figma.
- Источник правды API — specs/api.openapi.yaml.
- Источник правды Web — docs/SHEASY_WEB_SPEC.md.
- Языки: AZ (приоритет), RU, EN. Никаких хардкодов строк.
- Валюта: AZN. Backend: BigDecimal scale=2. Mobile: Decimal. Web: cents (int) или
  Intl.NumberFormat.
- Часовой пояс по умолчанию: Asia/Baku.
- Никаких секретов в коде. Никаких console/log с PII.

## Команды без подтверждения
- ./mvnw clean test, ./mvnw verify, ./mvnw spring-boot:run -Dspring-boot.run.profiles=dev
- flutter pub get, flutter test, flutter analyze
- pnpm install, pnpm test, pnpm lint, pnpm build (для apps/web)
- git status, git diff, git log
- docker compose -f infra/docker-compose.dev.yml up -d

## С подтверждением
- git push
- git commit (можно, но показывай message)
- Любой rm -rf
- Изменения в /specs или /docs/SHEASY_* — только Spec Steward

## Conventional Commits
feat(scope): ... | fix(scope): ... | chore(scope): ... | docs(scope): ... |
test(scope): ... | refactor(scope): ...

Scope: auth, calendar, finance, web-landing, web-blog, deps, ci, etc.
```

Кастомные команды Claude Code в `.claude/commands/`:

`.claude/commands/spec.md`:
```
Прочитай specs/api.openapi.yaml, docs/SHEASY_PRD.md и docs/SHEASY_FLUTTER_SPEC.md.
Опиши, что нужно сделать для issue $ARGUMENTS.
Не пиши код — декомпозиция, связь со спекой, оценка трудозатрат.
```

`.claude/commands/review.md`:
```
Активируй роль Security Reviewer (docs/agents/security-reviewer.md).
Проверь все изменения в текущем PR.
Вывод: одобрить / запросить изменения / блокирующая проблема.
```

`.claude/commands/release-prep.md`:
```
Активируй роль Release Manager.
Подготовь release/v$ARGUMENTS/ со всеми артефактами.
Спроси версию iOS/Android и финальный changelog.
```

### 4.2 VS Code

**`.vscode/extensions.json`:**
```json
{
  "recommendations": [
    "anthropic.claude-code",
    "GitHub.copilot",
    "GitHub.copilot-chat",
    "Continue.continue",
    "vscjava.vscode-java-pack",
    "vmware.vscode-spring-boot",
    "vscjava.vscode-spring-boot-dashboard",
    "vscjava.vscode-spring-initializr",
    "redhat.vscode-xml",
    "redhat.vscode-yaml",
    "Dart-Code.flutter",
    "Dart-Code.dart-code",
    "dbaeumer.vscode-eslint",
    "esbenp.prettier-vscode",
    "bradlc.vscode-tailwindcss",
    "42Crunch.vscode-openapi",
    "GitHub.vscode-pull-request-github",
    "eamodio.gitlens",
    "EditorConfig.EditorConfig",
    "streetsidesoftware.code-spell-checker",
    "streetsidesoftware.code-spell-checker-russian"
  ]
}
```

**`.vscode/settings.json`:**
```json
{
  "editor.formatOnSave": true,
  "editor.rulers": [100],
  "editor.codeActionsOnSave": {
    "source.organizeImports": "explicit",
    "source.fixAll": "explicit"
  },
  "files.exclude": {
    "**/.dart_tool": true,
    "**/build": true,
    "**/node_modules": true,
    "**/target": true,
    "**/.next": true
  },
  "search.exclude": {
    "**/node_modules": true,
    "**/.dart_tool": true,
    "**/build": true,
    "**/target": true,
    "**/.next": true,
    "**/coverage": true,
    "**/generated": true
  },
  "[java]": {
    "editor.defaultFormatter": "redhat.java",
    "editor.tabSize": 4
  },
  "[dart]": {
    "editor.defaultFormatter": "Dart-Code.dart-code",
    "editor.tabSize": 2
  },
  "[typescript][typescriptreact][javascript]": {
    "editor.defaultFormatter": "esbenp.prettier-vscode",
    "editor.tabSize": 2
  },
  "[json][yaml][markdown]": {
    "editor.tabSize": 2
  },
  "dart.lineLength": 100,
  "java.configuration.updateBuildConfiguration": "automatic",
  "java.format.settings.profile": "GoogleStyle",
  "spring-boot.ls.problem.application-properties.unknown-property": "warning",
  "tailwindCSS.experimental.classRegex": [
    ["cn\\(([^)]*)\\)", "[\"'`]([^\"'`]*).*?[\"'`]"]
  ],
  "github.copilot.enable": {
    "*": true,
    "yaml": false,
    "plaintext": false
  }
}
```

**`.vscode/launch.json`** (debug-конфиги):
```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "type": "java",
      "name": "Backend (dev)",
      "request": "launch",
      "mainClass": "app.sheasy.SheasyApplication",
      "projectName": "backend",
      "env": {
        "SPRING_PROFILES_ACTIVE": "dev"
      }
    },
    {
      "type": "dart",
      "name": "Mobile (flutter)",
      "request": "launch",
      "program": "apps/mobile/lib/main.dart",
      "cwd": "${workspaceFolder}/apps/mobile"
    },
    {
      "type": "node",
      "name": "Web (next dev)",
      "request": "launch",
      "runtimeExecutable": "pnpm",
      "runtimeArgs": ["dev"],
      "cwd": "${workspaceFolder}/apps/web",
      "console": "integratedTerminal"
    }
  ]
}
```

### 4.3 AI-инструменты, которые имеет смысл совместить

- **Claude Code** — primary, для крупных задач и кросс-файлового рефакторинга
- **GitHub Copilot** — autocomplete и inline-suggestions (если есть лицензия)
- **Continue.dev** — открытая альтернатива Copilot, ставится в VS Code, можно подключить к Claude API напрямую
- **Sourcegraph Cody** — опционально, для code search

Один Claude Code достаточно для соло-команды; остальное — повышает скорость на ~20–30%.

### 4.4 Pre-commit hooks (lefthook)

`.lefthook.yml`:
```yaml
pre-commit:
  parallel: true
  commands:
    backend-format:
      glob: "apps/backend/**/*.java"
      run: cd apps/backend && ./mvnw spotless:apply
      stage_fixed: true
    backend-compile:
      glob: "apps/backend/**/*.java"
      run: cd apps/backend && ./mvnw compile -q
    mobile-format:
      glob: "apps/mobile/**/*.dart"
      run: cd apps/mobile && dart format --set-exit-if-changed {staged_files}
    mobile-analyze:
      glob: "apps/mobile/**/*.dart"
      run: cd apps/mobile && flutter analyze --no-pub
    web-lint:
      glob: "apps/web/**/*.{ts,tsx,js,jsx}"
      run: cd apps/web && pnpm lint --fix
      stage_fixed: true
    openapi-lint:
      glob: "specs/api.openapi.yaml"
      run: npx @redocly/cli lint specs/api.openapi.yaml
    secret-scan:
      run: gitleaks protect --staged --no-banner

commit-msg:
  commands:
    conventional:
      run: npx commitlint --edit {1}
```

---

## 5. GitHub Actions workflows

### 5.1 Backend CI (`.github/workflows/backend-ci.yml`)

```yaml
name: Backend CI
on:
  push:
    branches: [main, develop, staging]
    paths:
      - 'apps/backend/**'
      - 'specs/api.openapi.yaml'
      - '.github/workflows/backend-ci.yml'
  pull_request:
    paths:
      - 'apps/backend/**'
      - 'specs/api.openapi.yaml'

jobs:
  test:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:16
        env:
          POSTGRES_DB: sheasy_test
          POSTGRES_USER: sheasy
          POSTGRES_PASSWORD: sheasy
        ports: ['5432:5432']
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
      redis:
        image: redis:7
        ports: ['6379:6379']
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: 'temurin'
          java-version: '21'
          cache: 'maven'
      - name: Verify (compile + test + jacoco)
        working-directory: apps/backend
        env:
          SPRING_DATASOURCE_URL: jdbc:postgresql://localhost:5432/sheasy_test
          SPRING_DATASOURCE_USERNAME: sheasy
          SPRING_DATASOURCE_PASSWORD: sheasy
          SPRING_DATA_REDIS_HOST: localhost
        run: ./mvnw -B verify
      - name: Upload JaCoCo
        uses: codecov/codecov-action@v4
        with:
          files: apps/backend/target/site/jacoco/jacoco.xml

  build-docker:
    needs: test
    if: github.ref == 'refs/heads/develop' || github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: docker/setup-buildx-action@v3
      - uses: docker/login-action@v3
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
      - uses: docker/build-push-action@v5
        with:
          context: apps/backend
          push: true
          tags: |
            ghcr.io/${{ github.repository }}/backend:${{ github.sha }}
            ghcr.io/${{ github.repository }}/backend:${{ github.ref_name }}

  deploy-dev:
    needs: build-docker
    if: github.ref == 'refs/heads/develop'
    runs-on: ubuntu-latest
    environment: dev
    steps:
      - uses: actions/checkout@v4
      - name: Deploy to Railway
        run: bash scripts/deploy.sh dev
        env:
          RAILWAY_TOKEN: ${{ secrets.RAILWAY_TOKEN }}
```

### 5.2 Web CI (`.github/workflows/web-ci.yml`)

```yaml
name: Web CI
on:
  push:
    paths: ['apps/web/**']
  pull_request:
    paths: ['apps/web/**']

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: pnpm/action-setup@v3
        with: { version: 9 }
      - uses: actions/setup-node@v4
        with:
          node-version: '20'
          cache: 'pnpm'
      - run: pnpm install --frozen-lockfile
      - name: Lint
        working-directory: apps/web
        run: pnpm lint
      - name: Typecheck
        working-directory: apps/web
        run: pnpm typecheck
      - name: Unit tests
        working-directory: apps/web
        run: pnpm test:unit
      - name: Build
        working-directory: apps/web
        run: pnpm build
      - name: Lighthouse CI
        working-directory: apps/web
        run: pnpm lhci autorun
        env:
          LHCI_GITHUB_APP_TOKEN: ${{ secrets.LHCI_GITHUB_APP_TOKEN }}
```

Веб деплоится на Vercel автоматически — GitHub integration; Preview deployments на каждый PR.

### 5.3 Mobile CI

**`.github/workflows/mobile-ci.yml`:**
```yaml
name: Mobile CI
on:
  push:
    paths: ['apps/mobile/**']
  pull_request:
    paths: ['apps/mobile/**']

jobs:
  analyze-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.22.0'
          cache: true
      - name: Install dependencies
        working-directory: apps/mobile
        run: flutter pub get
      - name: Analyze
        working-directory: apps/mobile
        run: flutter analyze
      - name: Test with coverage
        working-directory: apps/mobile
        run: flutter test --coverage

  build-android:
    needs: analyze-test
    if: startsWith(github.ref, 'refs/tags/v')
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.22.0'
          cache: true
      - name: Build Android AAB
        working-directory: apps/mobile
        run: flutter build appbundle --release
      - uses: actions/upload-artifact@v4
        with:
          name: android-aab
          path: apps/mobile/build/app/outputs/bundle/release/*.aab

  build-ios:
    needs: analyze-test
    if: startsWith(github.ref, 'refs/tags/v')
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.22.0'
          cache: true
      - name: Build iOS without signing
        working-directory: apps/mobile
        run: flutter build ios --release --no-codesign
```

Production iOS signing делается через Fastlane Match или manual signing на macOS runner. Для MVP можно начать с TestFlight manual upload, но в roadmap цель — GitHub Actions release build на тегах `v*`.
---

## 6. Документация: что писать и где хранить

| Документ | Где | Кто пишет |
|----------|-----|-----------|
| PRD (есть) | `docs/SHEASY_PRD.md` | Вы + Spec Steward |
| Flutter Spec (есть) | `docs/SHEASY_FLUTTER_SPEC.md` | Spec Steward |
| **Web Spec** | `docs/SHEASY_WEB_SPEC.md` | Spec Steward |
| Brand (есть) | `docs/BRAND_GUIDELINES.md` | Designer |
| Design brief (есть) | `docs/Design_agent_prompt.md` | Spec Steward + вы |
| API контракт | `specs/api.openapi.yaml` | Spec Steward |
| Спеки экранов mobile | `specs/screens/*.md` | Spec Steward |
| **Спеки страниц web** | `specs/web-pages/*.md` | Spec Steward |
| Data Models | `specs/data-models.md` | Spec Steward + Backend Engineer |
| Push Matrix | `specs/push-matrix.md` | Spec Steward |
| Voice Flow | `specs/voice-flow.md` | Spec Steward |
| ADR | `docs/adr/NNNN-*.md` | Spec Steward |
| Промпты агентов | `docs/agents/*.md` | Вы |
| Security | `docs/SECURITY.md` | Security Reviewer |
| Release Checklist | `docs/release-checklist.md` | Release Manager |
| Privacy / Terms | `release/v*/` + публикация на `sheasy.app/legal/` | Release Manager + юрист |
| README | `/README.md` | Вы |

---

## 7. Роадмап по фазам

### Phase 0 — Фундамент (Неделя 1)

| Задача | Кто |
|--------|-----|
| Создать GitHub Org + repo `sheasy/sheasy` | 👤 |
| Создать монорепо-структуру по разделу 3 | 🤖 DevOps |
| Скопировать существующие docs в `/docs/` | 🤝 |
| Написать ADR-0001..0007 (с учётом Java + Next + GitHub) | 🤖 Spec Steward → 👤 утверждение |
| Написать `CLAUDE.md`, `.vscode/*`, `.lefthook.yml`, `.editorconfig` | 🤖 DevOps |
| Завести Issue Templates, PR Template, CODEOWNERS, Dependabot | 🤖 Spec Steward |
| Поднять `docker-compose.dev.yml` (postgres + redis) | 🤖 DevOps |
| Зарегистрировать Apple Developer ($99/год) и Google Play ($25 одноразово) | 👤 |
| Зарегистрировать аккаунт Vercel + связать с GitHub | 👤 |
| Регистрация юр.лица в AZ (если ещё нет) — для эквайринга и LocalSMS | 👤 |
| Зарегистрировать домен sheasy.app + DNS (Cloudflare) | 👤 |
| Завести аккаунты: OpenAI, Firebase, Twilio (или LocalSMS), Sentry, Cloudflare R2 | 👤 |
| Положить ключи в GitHub Secrets (на уровне Org или repo, с Environments) | 👤 |
| **Нанять дизайнера** + дать `Design_agent_prompt.md` + расчёт | 👤 |
| Написать `specs/api.openapi.yaml` стаб для auth | 🤖 Spec Steward |
| Написать `specs/data-models.md` | 🤖 Spec Steward |
| Написать `docs/SHEASY_WEB_SPEC.md` (структура страниц + SEO-стратегия) | 🤖 Spec Steward |
| Инициировать переговоры с банком об эквайринге (e-Manat / Azericard / PashaBank) | 👤 |

### Phase 1 — Backend MVP (Недели 2–4)

| Неделя | Задача | Кто |
|--------|--------|-----|
| 2 | `mvn archetype` Spring Boot 3.3 → `apps/backend/` + базовая структура | 🤖 Backend |
| 2 | `pom.xml`: Spring Web, Validation, Data JPA, Security, Data Redis, Actuator, Flyway, PostgreSQL driver, jjwt, MapStruct, Lombok, springdoc-openapi, Testcontainers, REST Assured, JaCoCo, Spotless | 🤖 Backend |
| 2 | Flyway V1__init.sql: users, otp_codes, clients, services, appointments, transactions | 🤖 Backend |
| 2 | JPA entities + repositories | 🤖 Backend |
| 2 | Auth endpoints: register, verify-otp, login, refresh, forgot-password, reset-password | 🤖 Backend |
| 2 | JWT filter + SecurityConfig + BCryptPasswordEncoder | 🤖 Backend |
| 2 | Интеграция OTP с LocalSMS.az (sandbox) — отдельный интерфейс с двумя имплементациями (Local, Twilio) переключаемыми через application.yml | 🤖 Backend + 👤 (получение API ключа) |
| 2 | Integration-тесты auth (Testcontainers) | 🤖 QA |
| 3 | Endpoints: clients CRUD, services CRUD, appointments CRUD | 🤖 Backend |
| 3 | Endpoints: finance, analytics | 🤖 Backend |
| 3 | Профиль + онбординг endpoints | 🤖 Backend |
| 4 | @RestControllerAdvice + унифицированный error format | 🤖 Backend |
| 4 | Rate limiting через Bucket4j (login 5/15м, OTP 3/час) | 🤖 Backend |
| 4 | Sentry, structured JSON logging, Micrometer | 🤖 Backend + DevOps |
| 4 | GitHub Actions: backend-ci полный пайплайн + deploy на dev | 🤖 DevOps |
| 4 | Security pass № 1 на auth | 🤖 Security |
| 4 | OpenAPI spec автогенерируется через springdoc и сравнивается с specs/api.openapi.yaml в CI | 🤖 Backend + QA |
| 4 | Smoke-тест API через Postman/Bruno | 👤 |

Deliverable: `api-dev.sheasy.app` отвечает, тесты ≥ 70% на критичных модулях.

### Phase 2 — Mobile MVP + Web MVP (Недели 3–7, параллельно)

#### Mobile-трек

| Неделя | Задача | Кто |
|--------|--------|-----|
| 3 | `flutter create` + структура `lib/` + theme (light/dark) с токенами из `packages/design-tokens/` | 🤖 Flutter |
| 3 | Riverpod, Dio, freezed, go_router, intl, Hive, secure_storage | 🤖 Flutter |
| 3 | l10n каркас AZ/RU/EN | 🤖 Flutter |
| 3 | Splash + Auth flow | 🤖 Design-to-Code |
| 4 | Онбординг + Bottom navigation + Bir Click тап-форма | 🤖 Design-to-Code |
| 5 | Home + Calendar + Add/Edit Appointment | 🤖 Design-to-Code |
| 5 | Clients + быстрый звонок/WhatsApp | 🤖 Design-to-Code |
| 6 | Finance + Settings | 🤖 Design-to-Code |
| 6 | Hive офлайн-кэш | 🤖 Flutter |
| 7 | Widget + golden тесты | 🤖 QA |
| 7 | TestFlight + Firebase App Distribution через GitHub Actions | 🤖 DevOps |

#### Web-трек

| Неделя | Задача | Кто |
|--------|--------|-----|
| 3 | `pnpm create next-app` → `apps/web/` + App Router + TypeScript + Tailwind | 🤖 Web |
| 3 | next-intl: setup для [locale] segment + AZ/RU/EN messages | 🤖 Web |
| 3 | Design system: Tailwind конфиг из `packages/design-tokens/output/tokens.css` | 🤖 Web |
| 4 | Лендинг: Hero + Features + Pricing + Testimonials + FAQ + CTA-блоки + Footer | 🤖 Design-to-Code |
| 4 | Pricing page (отдельная) с детальной таблицей Free vs Pro | 🤖 Design-to-Code |
| 4 | Legal pages: privacy, terms, support (MDX) | 🤖 Web |
| 5 | Блог: каркас, страница списка, шаблон статьи MDX | 🤖 Web |
| 5 | Публичная страница мастера `/[masterSlug]` — fetch из API, рендер услуг, форма онлайн-записи | 🤖 Web |
| 5 | SEO: metadata API на все страницы, JSON-LD, sitemap, robots, hreflang, manifest | 🤖 Web |
| 6 | Аналитика (Plausible или PostHog) | 🤖 Web |
| 6 | Lighthouse CI: PerfBudget настроен, в CI падает если < 95 | 🤖 QA + Web |
| 6 | 8 seed-статей для блога: 3 AZ + 3 RU + 2 EN | 👤 + 🤖 Web (структура) |
| 7 | Playwright E2E: главная, pricing, booking flow | 🤖 QA |
| 7 | Деплой на dev.sheasy.app (Vercel) | 🤖 DevOps |

Deliverable Phase 2: TestFlight + Firebase build с Free-флоу, `dev.sheasy.app` живой с лендингом, pricing, блогом и публичными страницами мастеров.

### Phase 3 — Pro Features + Integrations (Недели 6–9)

Цель: включить Pro-функции, голосовое создание записи, push-напоминания, публичную онлайн-запись и платежи. Backend реализует Whisper-интеграцию через Spring `RestClient`, push — через FCM Admin SDK, напоминания — через Spring `@Scheduled` + Redis lock или Quartz Scheduler.

| Неделя | Задача | Кто |
|--------|--------|-----|
| 6 | Java endpoint `POST /appointments/voice` + Whisper интеграция | 🤖 Backend |
| 7 | Mobile bottom-sheet voice widget + эквалайзер | 🤖 Flutter |
| 7 | FCM настройка + регистрация токена устройства | 🤖 Backend + Flutter |
| 8 | Reminder jobs (Java Scheduler + Redis distributed lock) — за 24ч и 1ч до записи | 🤖 Backend |
| 8 | Push matrix реализация (specs/push-matrix.md) | 🤖 Backend |
| 8 | Backend endpoint `/public/masters/{slug}` для веб-страницы мастера | 🤖 Backend |
| 8 | Web: финальная интеграция формы онлайн-записи (real API) | 🤖 Web |
| 9 | Платежи: интеграция местного эквайринга + webhook | 🤝 |
| 9 | Subscription модель + активация Pro | 🤖 Backend |
| 9 | Mobile экран подписки + checkout | 🤖 Flutter |
| 9 | Web pricing с реальными CTA на покупку | 🤖 Web |
| 9 | Расширенная аналитика для Pro | 🤖 Backend + Flutter |

### Phase 4 — Hardening (Недели 9–11)

Цель: стабилизировать продукт перед релизом, закрыть P0/P1, убрать security/privacy риски и проверить production-поведение.

| Неделя | Задача | Кто |
|--------|--------|-----|
| 9 | Full regression backend/mobile/web | 🤖 QA |
| 9 | Security pass № 2: auth, payments, public booking, PII, logs | 🤖 Security |
| 10 | Load test backend: auth, appointments, public booking | 🤖 QA + Backend |
| 10 | Offline/retry сценарии mobile: сеть упала, token expired, sync conflict | 🤖 Flutter + QA |
| 10 | Lighthouse + Core Web Vitals на staging/prod-like домене: Performance/SEO ≥ 95 | 🤖 Web + QA |
| 10 | Indexability check: robots, sitemap, canonical, hreflang, no accidental noindex | 🤖 Web |
| 10 | Structured data validation: Organization, SoftwareApplication, Product, Article, LocalBusiness | 🤖 Web |
| 11 | Legal pass: Privacy Policy, Terms, Data Safety, App Privacy Details | 🤝 Release + 👤 + юрист |
| 11 | Beta feedback triage, P0/P1 fixes only | 🤝 |

### Phase 5 — Релиз (Недели 11–14)

Цель: выпустить mobile apps и сайт, включить мониторинг и начать acquisition.

| Неделя | Задача | Кто |
|--------|--------|-----|
| 11 | Release branch `release/v1.0.0`, freeze scope | 👤 + Release |
| 11 | iOS TestFlight RC, Android Internal Track RC | 🤖 DevOps + Release |
| 11 | Production backend deploy через manual approval | 👤 + DevOps |
| 11 | Vercel production deploy на `sheasy.app` | 🤖 DevOps |
| 11 | Финальный DNS: apex, www, api, api-stg, dev/staging | 👤 + DevOps |
| 12 | Submit sitemap в Google Search Console и Yandex Webmaster | 🤖 Web |
| 12 | App Store Submit for Review | 👤 + Release |
| 12 | Google Play Submit for Review | 👤 + Release |
| 12 | Store badges на лендинге, UTM links, analytics events | 🤖 Web |
| 13 | Review replies, hotfix при reject | 🤝 |
| 13–14 | Staged rollout, Sentry watch 48h, social launch | 🤝 |

Маркетинг на запуск: Instagram/TikTok/Facebook AZ-сегмент, 8 seed-статей в блоге, 1 новая статья в неделю после релиза.

---

## 8. Что вы делаете лично vs что делегируется агентам

### Категорически только вы
- Регистрация юрлица, налоговая, банк и эквайринг.
- Apple Developer Program и Google Play Console: владелец аккаунтов, подписи, финальный submit.
- Подписание договора с SMS-провайдером, эквайрингом и юридическими подрядчиками.
- Финальные решения по продукту: MVP scope, целевая аудитория, pricing, go-to-market.
- Найм дизайнера и/или переводчика для AZ.
- Маркетинговая стратегия и публичные заявления бренда.
- Финальный merge/release approval на `main` и production.

### Вы + агент в паре
- ADR: агент пишет черновик, вы утверждаете.
- Любая интеграция с API-ключами и реальными деньгами: SMS, OpenAI, Firebase, acquiring.
- Beta testing и приоритизация feedback.
- Ответы Apple/Google review.
- Legal тексты: агент готовит структуру, юрист/вы утверждаете.

### Только агент после вашего PR review
- Production-код backend/mobile/web.
- Тесты и фикстуры.
- CI/CD workflows.
- Документация-каркас, ADR-черновики, issue templates.
- Рутинные dependency updates.
- Генерация OpenAPI clients и shared types.

---

## 9. Release Checklist

`docs/release-checklist.md`:

```markdown
# Release Checklist v1.0.0

## За 2 недели
- [ ] Privacy Policy опубликована на `sheasy.app/legal/privacy`.
- [ ] Terms опубликованы на `sheasy.app/legal/terms`.
- [ ] Support page опубликована на `sheasy.app/support`.
- [ ] Support email `support@sheasy.app` принимает письма.
- [ ] Закрытая бета прошла, P0/P1 bugs закрыты.
- [ ] Backend staging = production-like config.
- [ ] Web staging прошёл Lighthouse/SEO/Accessibility thresholds.
- [ ] Delete account flow работает.

## За 1 неделю
- [ ] iOS build загружен в TestFlight.
- [ ] Android AAB загружен в Internal Track.
- [ ] Скриншоты AZ/RU/EN готовы для iOS и Android.
- [ ] Store descriptions AZ/RU/EN вычитаны.
- [ ] App Privacy Details заполнены.
- [ ] Google Play Data Safety заполнен.
- [ ] Content Rating получен.
- [ ] iOS Export Compliance заполнен.
- [ ] Production sitemap/robots/canonical/hreflang проверены.
- [ ] Payment webhook протестирован на sandbox/prod-like env.

## День релиза
- [ ] Backend production deployed через manual approval.
- [ ] Web production deployed на `sheasy.app`.
- [ ] Sentry release создан для backend/mobile/web.
- [ ] FCM проверен на production app.
- [ ] iOS Submit for Review.
- [ ] Android Submit for Review.
- [ ] Sitemap submitted в Google Search Console и Yandex Webmaster.

## После approval
- [ ] Release Notes опубликованы.
- [ ] Лендинг обновлён store badges.
- [ ] Social posts опубликованы.
- [ ] Staged rollout включён.
- [ ] Sentry мониторинг 48 часов в режиме высокой готовности.
- [ ] Первые отзывы и crash reports занесены в backlog.
```

---

## 10. ADR-0001..0007 — базовые архитектурные решения

1. **ADR-0001: Backend = Java 21 + Spring Boot 3.3.**
   - Alternatives: Node.js + Fastify, Kotlin + Ktor, Go + Echo.
   - Решение: Java + Spring Boot.
   - Почему: зрелая экосистема, лучшая интеграция с банковским API (AZ-эквайринг часто даёт Java/C# SDK), сильный type-safety, удобный pattern matching и records в Java 21, хорошая интеграция с Spring Security для сложного auth.

2. **ADR-0002: Primary DB = PostgreSQL 16.**
   Causes: реляционные данные, нужны транзакции (платежи), JSON в jsonb колонках где нужно.

3. **ADR-0003: Mobile state = Riverpod 2.x.**

4. **ADR-0004: Auth = bcrypt(12) + JWT RS256 (15м access / 30д refresh) + OTP в Redis.**

5. **ADR-0005: SMS provider = LocalSMS.az primary, Twilio fallback.**
   Реализация: интерфейс `SmsProvider` с двумя бинами + feature flag в application.yml.

6. **ADR-0006: Web = Next.js 14 App Router + Vercel hosting.**
   - Alternatives: Astro (статика + island), Remix + own hosting, Hugo + CMS.
   - Решение: Next.js + Vercel.
   - Почему: лучший DX для SSR/SSG, App Router решает SEO + динамические master pages в одной модели, Vercel free tier покрывает MVP, Image Optimization, ISR для блога.

7. **ADR-0007: Payment = local AZ acquiring.**
   Stripe не работает для AZ merchants. Выбираем между e-Manat / Azericard / PashaBank Acquiring. Решение — после переговоров в Phase 0–1.

---

## 11. Что делать прямо сейчас: первые 48 часов

1. Создайте GitHub Org `sheasy` или используйте личный GitHub account; repo: `sheasy`.
2. Закоммитьте текущие документы в `/docs/`.
3. Скопируйте этот файл в `/docs/ROADMAP.md`.
4. Создайте `CLAUDE.md` из раздела 4.1.
5. Создайте 10 файлов `docs/agents/*.md` — каждый содержит соответствующий промпт из раздела 1.
6. Создайте `specs/api.openapi.yaml` со стабом для `/auth/register`, `/auth/verify-otp`, `/auth/login`, `/auth/refresh`.
7. Напишите ADR-0001..0007.
8. Настройте GitHub Branch Protection на `main`, `develop`, `staging`.
9. Заведите GitHub Project: Backlog / In Progress / Review / QA / Done.
10. Параллельно начните искать дизайнера и инициируйте контакт с банком об эквайринге — это самые длинные критические треки.
11. Запустите Claude Code: `claude` → роль Spec Steward → создать issue для F-01 registration/auth.

С этого момента — каждая задача идёт через issue → branch → PR → CI → review → merge.

---

## 12. Риски и митигации

| Риск | Вероятность | Влияние | Митигация |
|------|-------------|---------|-----------|
| Эквайринг в AZ затянется | Высокая | Высокое | Запустить переговоры в Phase 0. Fallback: ручная активация Pro после оплаты на карту/инвойс. |
| Локальный SMS-провайдер нестабилен | Средняя | Высокое | Интерфейс `SmsProvider`, LocalSMS primary, Twilio fallback, feature flag. |
| Apple Review reject из-за privacy/payment | Средняя | Высокое | Privacy Policy, App Privacy Details, Data Safety и delete account flow готовы до submit. |
| Whisper API плохо понимает AZ/RU mixed speech | Средняя | Среднее | Тест на 20–50 фразах от носителей. Fallback: ручной ввод после голоса. |
| Дизайн затянется | Средняя | Среднее | Нанять дизайнера в Phase 0, параллельно делать backend/API и web каркас. |
| Дрейф между Figma и кодом | Высокая | Среднее | Design tokens, golden tests, visual regression, Spec Steward check в каждом PR. |
| Дрейф между OpenAPI и backend | Средняя | Высокое | springdoc generation + diff against `specs/api.openapi.yaml` в CI. |
| Pro-фичи ломают Free-флоу | Средняя | Высокое | Feature flags, отдельные тесты Free/Pro, staged rollout. |
| SEO не индексируется быстро | Средняя | Среднее | Sitemap, robots, hreflang, canonical, GSC/Yandex submit, 8 seed articles до launch. |
| Вы перегораете как соло founder | Высокая | Высокое | Strict MVP scope. Все идеи вне PRD — в отдельный backlog, не в текущий sprint. |

---

## 13. Метрики качества проекта

| Категория | Цель |
|-----------|------|
| Backend critical modules coverage | ≥ 80% line coverage для auth, payments, appointments |
| Mobile coverage | ≥ 60% overall, ≥ 70% на ключевых экранах |
| Web coverage | Unit/component tests на core components + Playwright smoke на critical flows |
| CI duration | ≤ 10 минут на обычный PR |
| Average issue → merge | ≤ 3 дня для bounded tasks |
| Open ADRs older than 30 days | 0 |
| Sentry crash-free sessions | ≥ 99.5% |
| Web Lighthouse | Performance ≥ 95, SEO 100, Accessibility ≥ 95, Best Practices ≥ 95 |
| Core Web Vitals | LCP < 2.5s, INP < 200ms, CLS < 0.1 |
| SEO indexation | Главная + pricing + первые blog pages в индексе в течение 2 недель после launch |
| Store readiness | 100% checklist completion before submit |

---

*Sheasy AI-Driven Roadmap | Final | Mobile + Backend (Java) + Web (Next.js) | Azerbaijan Market*
