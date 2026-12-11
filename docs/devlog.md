# Devlog

## 2026-12-11: Planning documents added

- Added the specification, requirements, Milestone 1 plan, agent guide and demo to the repository.
- Resolved 25 contradictions between them; see [decision 0001](decisions/0001-reconcile-planning-documents.md). The main changes: releases are created in Development and promoted unchanged to Production; Production actions are Admin only in M1; the Dart validator must match the TypeScript validator on every fixture; directory ownership was fixed for every agent.
- Set up the branching workflow: `main` holds the stable version; all work happens on `phase/*`, `feat/*`, `fix/*`, `docs/*` or `chore/*` branches and is merged after review (AGENTS.md section 3).
- Next: Phase 0 (Foundations) on branch `phase/0-foundations`.
