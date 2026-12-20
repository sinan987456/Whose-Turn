# ADR-0004: GitHub Actions CI on `main` and Deterministic Fairness Fallback

- **Status:** Accepted
- **Date:** 2026-12-20
- **Team:** T01 (Whose Turn / Sıra Kimde?)

## Context

P1 requires an automated CI workflow running on `main` to catch regressions early, and P2 fairness/turn logic must remain predictable and testable without requiring external AI APIs during test runs.

## Decision

1. **CI Pipeline (`.github/workflows/ci.yml`):** Run on every `push` and `pull_request` targeting `main` on `ubuntu-latest` using `subosito/flutter-action@v2` (`stable` channel):
   - `flutter pub get`
   - `flutter analyze`
   - `flutter test`
2. **Deterministic Fairness & Testability:** Keep fairness scoring (`lib/fairness_service.dart`), task effort weighting (`lib/task_effort.dart`), routing (`lib/router/app_router.dart`), and state transitions (`lib/state/app_controller.dart`) pure/injectable so CI runs fast and offline without live Firebase or AI endpoints.

## Consequences

- Every PR and push to `main` automatically validates static analysis and the full unit/widget test suite.
- Broken builds or lint regressions cannot slip into `main` unnoticed.
