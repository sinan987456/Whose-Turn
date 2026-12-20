# ADR-0003: Owner-Based and Membership-Scoped Firestore Security Rules

- **Status:** Accepted
- **Date:** 2026-12-20
- **Team:** T01 (Whose Turn / Sıra Kimde?)

## Context

Without deployed Firestore security rules, authenticated users could read or overwrite private user workspaces or modify groups they do not belong to.

## Decision

Enforce strict authentication, owner-based, and membership-based rules in `firestore.rules`:

1. **Default Deny:** Deny all reads and writes unless explicitly matched.
2. **User Profiles & Personal Workspace (`users/{userId}`):**
   - `users/{userId}` is readable by signed-in users for `WT-XXXXXX` member lookup, writable only when `request.auth.uid == userId`, and cannot be deleted.
   - `users/{userId}/personal_workspace/{docId}` allows `read, write` **only** to its owner (`signedIn() && request.auth.uid == userId`).
3. **Groups (`groups/{groupId}`):**
   - Group creation requires `request.resource.data.ownerUid == request.auth.uid`.
   - Group deletion is restricted to the owner (`isGroupOwner(groupId)`).
   - Subcollections (`tasks`, `history`, `ratings`, `reviews`, `members`) require group membership (`isMember(groupId)`), with member profile writes and reviews scoped to the acting user (`request.auth.uid == memberId` / `request.auth.uid == authorId`).

## Consequences

- Users cannot read or tamper with another user's private `personal_workspace` documents.
- Unauthorized group deletions or unauthenticated reads/writes are rejected server-side in Firestore.
