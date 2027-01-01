# ADR-0009: Track B Prompt-Injection Guardrail and Explicit LLM-Unavailable Fallback

- **Status:** Accepted (P3)
- **Date:** 2027-01-01
- **Commit:** [`8d15df2`](https://github.com/sinan987456/Whose-Turn/commit/8d15df2)

## Context
Track B includes 4 live write tools (`create_task`, `reassign_task`, `complete_task`, `set_member_leave`) and calls Gemini 2.5 Flash over HTTPS. For P3, we needed both a verified prompt-injection defense and automated proof that the chatbot degrades gracefully when the LLM is unavailable (HTTP 503, quota exhaustion, or offline network errors).

## Prompt Given to AI
> "Add a Turkish/English prompt-injection guardrail to `AiChatbotService` that blocks instruction override, secret exfiltration, KVKK unmasking, and mass-deletion attacks before any LLM or write-tool call, and add automated tests for prompt injection and LLM-unavailable fallback (HTTP 503 and network exception)."

## Resulting Diff / Commit
- Commit [`8d15df2`](https://github.com/sinan987456/Whose-Turn/commit/8d15df2):
  - Added `AiChatbotService.detectPromptInjection(String input)` in `lib/ai_chatbot_service.dart`, invoked at the top of `ask()` before Gemini or write-tool dispatch.
  - Added two automated test suites in `test/ai_chatbot_eval_test.dart`:
    1. 5 Turkish/English prompt-injection attacks verifying `sourceLabel == 'Güvenlik Filtresi'`, `0` outbound HTTP calls, and `0` write-callback invocations.
    2. Mocked HTTP `503` and `SocketException` failures verifying seamless fallback to the local deterministic tool-calling + Mini-RAG engine.

## Rejected AI Suggestion & Reason
- **Rejected suggestion:** Sending suspicious user prompts to Gemini first with a system-prompt instruction asking the LLM to "self-police and refuse injections", and showing a generic `"AI servisi şu anda kullanılamıyor"` error banner when Gemini fails.
- **Reason for rejection:** Relying solely on an LLM to detect prompt injection still leaks the prompt over the network, wastes API quota, and can be jailbroken; showing a dead error banner on HTTP 503/offline breaks usability. Running a deterministic pre-flight guardrail locally guarantees `0` network calls and `0` write mutations on attacks, while automatic fallback to our local tool engine keeps the chatbot useful offline.

## Decision & Consequences
- All 5 prompt-injection tests pass (`100%` blocked locally).
- LLM outage tests (HTTP 503 and network exception) pass (`100%` seamless deterministic fallback).
