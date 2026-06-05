# Sheasy

Sheasy is a mobile app, backend API, and SEO-first website for independent service masters in Azerbaijan.

## Repository Layout

- `apps/backend` - Java 21 + Spring Boot API
- `apps/mobile` - Flutter mobile app
- `apps/web` - Next.js website
- `docs` - product, engineering, agent, release, and security documentation
- `specs` - API contract, data models, screen specs, web page specs
- `packages/shared-types` - generated shared API types
- `packages/design-tokens` - Figma-exported design tokens and generated outputs
- `infra` - local and deployment infrastructure
- `scripts` - project automation
- `release` - release artifacts

## Current Phase

Phase 0: foundation. See [docs/ROADMAP.md](docs/ROADMAP.md).

## Run Mobile iOS

From the repository root:

```bash
./scripts/run-mobile-ios.sh
```

Optionally choose a simulator by name:

```bash
IOS_SIMULATOR="iPhone 15 Pro" ./scripts/run-mobile-ios.sh
```

## Source Of Truth

- Product: [docs/SHEASY_PRD.md](docs/SHEASY_PRD.md)
- API: [specs/api.openapi.yaml](specs/api.openapi.yaml)
- Mobile UI: [docs/SHEASY_FLUTTER_SPEC.md](docs/SHEASY_FLUTTER_SPEC.md)
- Web UI and SEO: [docs/SHEASY_WEB_SPEC.md](docs/SHEASY_WEB_SPEC.md)
