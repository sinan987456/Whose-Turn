# ADR-0005: Track B AI Assistant with Gemini Tool-Calling, Multi-Turn Memory, and In-App Mini-RAG

- **Status:** Accepted
- **Date:** 2026-12-22
- **Team:** T01 (Whose Turn / Sıra Kimde?)
- **Resulting Commits:** [`b818f97`](https://github.com/sinan987456/Whose-Turn/commit/b818f97), [`070e718`](https://github.com/sinan987456/Whose-Turn/commit/070e718), [`5505ef7`](https://github.com/sinan987456/Whose-Turn/commit/5505ef7)

## Prompt Given to AI
> "Build a Track B Generative AI chatbot inside our Flutter Whose Turn app that uses Gemini Function Calling (tool-calling) and RAG over our task difficulty guide, fairness/KVKK policies, and live group workload/history, with multi-turn memory and an offline deterministic fallback."

## Context
P2 requires the deep AI track (Track B — RAG / tool-calling) to run directly inside the app rather than only in a notebook, and to be verifiable with an evaluation set of at least 20 questions. A plain chat prompt without tools would hallucinate member effort totals and task turns.

## Decision
1. Implemented `AiChatbotService` (`lib/ai_chatbot_service.dart`) with **8 Gemini `functionDeclarations` tools**: `get_workload_summary`, `suggest_next_assignee`, `check_rating_bias`, `search_knowledge_and_history` (12-document Mini-RAG), `recommend_teammates_for_project`, `get_member_profile_report`, `plan_weekly_schedule`, and `analyze_task_queue`.
2. Added KVKK-compliant name masking (`Member_1`, `Member_2`) before outbound Gemini API requests and automatic restoration in displayed replies.
3. Added a floating circular assistant button (`Key('ai-chatbot-fab')`) and `showAiChatbotSheet` (`lib/ai_chatbot_sheet.dart`) displaying invoked tool & RAG source badges plus inline one-tap actions (`Sıraları Adil Dengele`).

## AI Suggestion We Rejected (and Why)
- **Rejected Suggestion:** The AI initially suggested placing an additional `"AI Asistan"` quick-action card inside both the personal and group Home quick-action grids alongside the floating circular bottom-right button, and using a robot icon (`Icons.smart_toy_rounded`) with raw emoji badges (`⚙`, `📚`).
- **Reason for Rejection:** Duplicating entry points cluttered the Home screen, and robot/sparkle/emoji badges made the app look overly "AI-generated" rather than a polished consumer product. We removed the duplicate grid cards (commit `6871608`) and replaced them with a single bottom-right circular chat button (`Icons.chat_bubble_outline_rounded`) and clean Material icons.

## Consequences
- Every answer is grounded in live workspace state and policy documents, passing **30/30 (100%)** on our automated Track B evaluation suite (`lib/ai_eval_runner.dart`, `test/ai_chatbot_eval_test.dart`, `docs/eval/track_b_eval_set.md`) and runnable live inside the app via `lib/ai_eval_sheet.dart`.
