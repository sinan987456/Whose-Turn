# AGENTS.md — Whose Turn (Sıra Kimde?)

This file defines repository conventions, safety guardrails, verification commands, and the multi-agent workflow for AI coding assistants working on **Whose Turn (`Sıra Kimde?`)**.

## 1. Project Overview & Architecture
- **Stack:** Flutter (Dart), Firebase Auth, Cloud Firestore, Firebase Cloud Messaging (FCM), Gemini 2.5 Flash Function Calling + Mini-RAG.
- **State & Navigation:** `ChangeNotifier` (`lib/state/app_controller.dart`) + Router API (`lib/router/app_router.dart`). Do not collapse screens back into a single monolithic `setState` widget.
- **Core Modules:**
  - `lib/main.dart`: App bootstrap, workspace UI, Settings, and modals.
  - `lib/ai_chatbot_service.dart` & `lib/ai_chatbot_sheet.dart`: Track B AI chatbot (12 tools: 8 read + 4 write), 16-doc Mini-RAG, KVKK name masking, prompt-injection guardrail, and deterministic offline fallback.
  - `lib/ai_eval_runner.dart` & `lib/ai_eval_sheet.dart`: 30-question Track B evaluation runner (shared between CI and in-app UI).
  - `lib/ai_recommendation_service.dart`: Bayesian-smoothed (`prior = 3.5`) teammate and project ranking.
  - `lib/task_effort.dart`: Effort classification (1–5), category inference, and due-date helpers.
  - `lib/push_notification_service.dart`: FCM permission, token sync to `users/{uid}`, and turn-reminder payload builder.
  - `lib/kvkk_privacy_sheet.dart`: KVKK Law No. 6698 privacy notice, masking preview, and Art. 11 JSON export.
  - `lib/app_localization.dart`: Full Turkish/English (`tr`/`en`) localization map.

## 2. Security, Privacy & KVKK Rules (Mandatory)
- **Never commit secrets:** `lib/firebase_options.dart`, `android/app/google-services.json`, `.env`, `android/key.properties`, and `*.jks` must remain gitignored. CI uses `lib/firebase_options.example.dart`; release APK builds restore secrets from GitHub Actions Secrets.
- **Owner-based Firestore isolation:** Never widen `firestore.rules` to allow cross-user reads of `users/{uid}/personal_workspace` or non-member reads of private groups.
- **KVKK AI Anonymization:** All outbound LLM calls must replace real member names with aliases (`Member_1`, `Member_2`, ...) before leaving the device and restore names locally.
- **Prompt-Injection Guardrail:** `AiChatbotService.detectPromptInjection` must run before any LLM call or write-tool callback.

## 3. Required Verification Commands
Before committing any change to `main`, run and pass all three commands with **0 issues**:
```bash
flutter analyze
flutter test
flutter test test/integration/app_flow_integration_test.dart
```

## 4. Coding & UI Conventions
- Keep Turkish/English strings synchronized in `lib/app_localization.dart` whenever adding UI copy.
- Keep the existing vibrant magenta/cobalt/turquoise theme (`lib/app_theme.dart`) and natural, non-robotic Turkish labels.
- Every architectural decision must be documented in `docs/adr/` with: AI prompt, resulting commit/diff link, and at least one rejected AI suggestion with rationale.

## 5. Sub-Agent Workflow Protocol
Complex features follow a four-role sub-agent pipeline:
1. **Planner:** Reads relevant files, defines exact scope, edge cases, and acceptance criteria.
2. **Implementer:** Makes minimal, well-typed code changes following `AGENTS.md`.
3. **Reviewer:** Audits diff for logic bugs, security/KVKK regressions, and lint compliance.
4. **Tester:** Adds or updates unit/integration tests and verifies `flutter analyze` + `flutter test` pass.

Sanitized transcripts (with personal data, usernames, and local paths removed) are archived under `docs/transcripts/`.
