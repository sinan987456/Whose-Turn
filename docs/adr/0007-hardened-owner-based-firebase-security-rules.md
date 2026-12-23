# ADR-0007: Hardened Owner-Based Firestore & Storage Security Rules

- **Status:** Accepted
- **Date:** 2026-12-22
- **Team:** T01 (Whose Turn / Sıra Kimde?)
- **Resulting Commits:** [`220ce5c`](https://github.com/sinan987456/Whose-Turn/commit/220ce5c), [`c7b459a`](https://github.com/sinan987456/Whose-Turn/commit/c7b459a)

## Prompt Given to AI
> "Audit our Firestore and Storage security rules so users cannot access each other's private data, enforce owner-based and member-scoped rules, and deploy them to our Firebase project whose-turn-90bfc."

## Context
An audit of the initial `firestore.rules` and `storage.rules` revealed overly permissive rules: `groups/{groupId}` allowed `get, list: if signedIn()` (exposing private groups to non-members), and `storage.rules` allowed any authenticated user to read or write proof photos in any group.

## Decision
1. Hardened `firestore.rules` and deployed to `whose-turn-90bfc`:
   - `users/{userId}/personal_workspace/{docId}` is strictly owner-only (`request.auth.uid == userId`).
   - `groups/{groupId}` restricts `get` to members, owners, or `isPublic == true`, locks `ownerUid` against hijacking, and restricts settings changes and deletion (`groups`, `history`, `ratings`, `reviews`) to `isGroupOwner(groupId)`.
   - All group subcollections (`members`, `tasks`, `history`, `ratings`, `reviews`) require `isMember(groupId)`, with an explicit catch-all `match /{document=**} { allow read, write: if false; }`.
2. Hardened `storage.rules` so proof photo reads/uploads verify Firestore group membership (`isGroupMember(groupId)`) and deletes require `isGroupOwner(groupId)`.

## AI Suggestion We Rejected (and Why)
- **Rejected Suggestion:** The AI initially suggested keeping `allow get, list: if signedIn();` on `groups/{groupId}` so invite-code lookup queries would be simpler, and upgrading the Firebase project to the paid Blaze plan solely to activate Cloud Storage.
- **Reason for Rejection:** Keeping `allow get, list: if signedIn()` violated data isolation by letting any signed-in user inspect private groups. We rejected that and scoped `get`/`list` to members, public groups, and single-result invite lookups (`request.query.limit <= 1`). We also rejected upgrading to Blaze since our Spark-plan Firestore fallback already stores compressed proof images with 7-day cleanup at zero cost.

## Consequences
- Private user workspaces and private groups are isolated server-side in Firestore, verified by successful `firebase deploy --only firestore:rules --project whose-turn-90bfc`.
