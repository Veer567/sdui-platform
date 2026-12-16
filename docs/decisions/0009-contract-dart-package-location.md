# 0009: Dart contract package location

- Status: Accepted
- Date: 2026-12-16
- Affects: `contract/dart/`, `sdk/pulse_flutter/`
- Related rules: AGENTS §2, C-10

## Context

Phase 1 requires Dart models and a Dart validator that reach the same verdict as the TypeScript validator on every fixture (C-10). Under `AGENTS.md` §2, the Contract agent owns `contract/` and `docs/reference/`, while the SDK agent owns `sdk/`.

## Decision

Place the Dart contract package (`pulse_contract`) at `contract/dart/`. It has no Flutter UI dependency and targets pure Dart (`sdk: ^3.7.0`), allowing `dart analyze`, `dart format`, and `dart test` to run directly in Phase 1 without modifying `sdk/pulse_flutter/`. In Phase 2, `sdk/pulse_flutter` will depend on `pulse_contract` by path (`../../contract/dart`).

## Consequences

- Strict directory ownership is preserved in Phase 1.
- Both TypeScript (`@pulse/contract`) and Dart (`pulse_contract`) contract implementations live together under `contract/`, alongside `contract/schemas/` and `contract/fixtures/`.
