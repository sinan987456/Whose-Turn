# ADR-0001: Separate State Management (`AppController`) and Navigator 2.0 Router

- **Status:** Accepted
- **Date:** 2026-12-20
- **Team:** T01 (Whose Turn / Sıra Kimde?)

## Context

In P1, all UI screens, Firebase Auth state, active group selection, tab switching, and personal/demo task lists lived inside a single `StatefulWidget` (`_HomePageState`) using `setState` and a `MaterialApp(home: AuthGate())` wrapper. This tightly coupled domain state to the widget tree and lacked URL/route-based navigation.

## Decision

1. Extract domain, session, tab, search, and personal-workspace state into `AppController` (`ChangeNotifier`) in `lib/state/app_controller.dart`.
2. Extract shared models (`MemberProfile`, `Task`, `HistoryEntry`, `profileColors`) with serialization (`toMap` / `fromMap`) into `lib/models/chore_models.dart`.
3. Implement declarative routing using Flutter's `Router` API (`AppRoute`, `AppRouteParser`, `AppRouterDelegate`) in `lib/router/app_router.dart`, wired into `SiraKimdeApp` via `MaterialApp.router` in `lib/main.dart`.
4. Keep `HomePage` subscribed to `AppController` via `AnimatedBuilder` so widgets only hold ephemeral form/controller state (such as `TextEditingController`) and delegate domain mutations to `AppController`.

## Consequences

- Authentication (`/auth`), tabs (`/`, `/history`, `/team`, `/profile`, `/fairness`, `/groups`), and back-button handling (`popRoute`) work deterministically and are unit-testable without Firebase network calls (`AppController(enableFirebaseSync: false)`).
- UI widgets remain decoupled from Firestore/Auth listeners.
