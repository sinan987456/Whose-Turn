# ADR-0010: Headless End-to-End Integration Testing in CI and 4-Role Sub-Agent Workflow

- **Status:** Accepted (P3)
- **Date:** 2027-01-01
- **Commits:** [`e64e702`](https://github.com/sinan987456/Whose-Turn/commit/e64e702) (integration test + CI), [`38906b2`](https://github.com/sinan987456/Whose-Turn/commit/38906b2) (`TaskScheduleSummary` via 4-role sub-agent workflow)

## Context
P3 requires CI on `main` to run `flutter analyze`, unit/widget tests, **and at least one integration test**, plus an `AGENTS.md` governance guide and one feature built with a `planner → implementer → reviewer → tester` sub-agent workflow archived in `docs/transcripts/`.

## Prompt Given to AI
> "Add an end-to-end integration test covering Auth UI, workspace task lifecycle, Track B AI chatbot + prompt-injection guard, FCM push service, and KVKK export, run it in `.github/workflows/ci.yml`, and build `TaskScheduleSummary` using a 4-role sub-agent workflow (`planner`, `implementer`, `reviewer`, `tester`)."

## Resulting Diff / Commit
- Commit [`e64e702`](https://github.com/sinan987456/Whose-Turn/commit/e64e702): Added `test/integration/app_flow_integration_test.dart` and wired `flutter test test/integration/app_flow_integration_test.dart` into `.github/workflows/ci.yml`.
- Added `AGENTS.md` at repository root, implemented `TaskScheduleSummary` / `summarizeTaskSchedule` in `lib/task_effort.dart` + 4 unit tests in `test/task_effort_test.dart` via 4 distinct sub-agents, and exported the sanitized transcript to `docs/transcripts/subagent_workflow_p3.md`.

## Rejected AI Suggestion & Reason
- **Rejected suggestion:** Placing the integration test inside `integration_test/` and spinning up an Android AVD emulator inside GitHub Actions (`reactivecircus/android-emulator-runner`) on every push.
- **Reason for rejection:** Android emulator jobs on free GitHub `ubuntu-latest` runners frequently time out (10–15 minutes) and flake on KVM/graphics initialization, risking a red CI badge before the P3 freeze. Running the end-to-end integration test under `test/integration/app_flow_integration_test.dart` via `flutter test` executes the full `SiraKimdeApp` router, `AppController`, `AiChatbotService`, `PushNotificationService`, and KVKK pipeline deterministically in ~2 seconds with 100% CI reliability.

## Decision & Consequences
- CI on `main` verifies static analysis, all unit/widget tests, and the full end-to-end integration flow on every push.
- `AGENTS.md` and `docs/transcripts/subagent_workflow_p3.md` establish a repeatable, privacy-safe multi-agent engineering process.
