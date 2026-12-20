# ADR-0002: Firebase Auth and Firestore Persistence Schema

- **Status:** Accepted
- **Date:** 2026-12-20
- **Team:** T01 (Whose Turn / Sıra Kimde?)

## Context

P1 feedback noted that workspace data lived only in memory unless users entered a collaborative group, and required real Firebase Authentication plus Firestore persistence across sessions and restarts.

## Decision

1. **Authentication:** Use Firebase Auth (`Email/Password`) via `AppController.signInWithEmail`, `AppController.registerWithEmail`, and `FirebaseAuth.instance.userChanges()`.
2. **User Directory & Unique IDs:** Store signed-in user directory metadata at `users/{uid}` (managed by `GroupService.ensureUserDirectoryProfile`) with deterministic invite/member IDs (`WT-XXXXXX` via `GroupService.generateUserCode(uid)`).
3. **Personal Workspace Persistence:** Persist signed-in user's personal/demo members, tasks, turn indices, active profile, and completion history at `users/{uid}/personal_workspace/state` so personal boards survive app restarts even outside shared groups.
4. **Shared Groups:** Store collaborative workspaces at `groups/{groupId}` with subcollections `members/{uid}`, `tasks/{taskId}`, `history/{historyId}`, `ratings/{ratingId}`, and `reviews/{reviewId}`.

## Consequences

- Signed-in users immediately get cloud-persisted personal state as well as real-time multi-user groups under Firebase project `whose-turn-90bfc`.
- All domain models support round-trip map serialization (`toMap` / `fromMap`) in `lib/models/chore_models.dart`.
