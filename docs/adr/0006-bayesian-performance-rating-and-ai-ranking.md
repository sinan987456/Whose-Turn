# ADR-0006: Bayesian-Smoothed Performance Rating and AI Teammate/Project Ranking

- **Status:** Accepted
- **Date:** 2026-12-22
- **Team:** T01 (Whose Turn / Sıra Kimde?)
- **Resulting Commit:** [`b818f97`](https://github.com/sinan987456/Whose-Turn/commit/b818f97)

## Prompt Given to AI
> "Add a teammate performance rating system where members rate each other's performance (1-5 stars, tags, comments) visible on their profiles, and rank high-rated, skill-relevant teammates and open projects higher via an AI recommendation engine."

## Context
Users want to discover reliable teammates and well-matched projects across the app. Ranking solely by raw star averages unfairly favors someone with a single 5★ review over a teammate with twenty 4.8★ reviews, and completely hides brand-new unrated members.

## Decision
1. Added `MemberPerformanceRating` (`stars`, `tags`, `comment`) to `MemberProfile` (`lib/models/chore_models.dart`) and `AppController.rateMemberPerformance(...)` (`lib/state/app_controller.dart`) with self-rating prevention and Firestore persistence.
2. Implemented `AiRecommendationService` (`lib/ai_recommendation_service.dart`) using a **Bayesian-smoothed rating formula** (`prior = 3.5`, `weight = 2.0`) combined with skill/role relevance (50%), smoothed rating (35%), and verified completed activity (15%).
3. Integrated the ranked recommendations into both **Ekip** (`lib/main.dart`), **Gruplar → Keşfet** (`lib/groups.dart`), and the chatbot's `recommend_teammates_for_project` tool.

## AI Suggestion We Rejected (and Why)
- **Rejected Suggestion:** The AI initially proposed sorting teammates strictly by raw average star rating descending and placing unrated members at the very bottom regardless of skill match.
- **Reason for Rejection:** Raw star sorting creates a cold-start problem where new users with exact needed skills (e.g., `Flutter` or `UI/UX`) are buried below unrelated high-rated members, and a single lucky 5★ rating beats consistent long-term contributors. We rejected raw sorting in favor of Bayesian smoothing plus skill-match weighting.

## Consequences
- High-performing, relevant teammates naturally surface at the top of project recommendations while newcomers with matching skills remain discoverable.
