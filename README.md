# Pulse

Server-driven UI platform for Flutter: build screens in a web CMS, publish them, and the Flutter SDK renders them without a new app release.

**Status:** planning complete; Milestone 1 implementation starts with Phase 0 (Foundations).

## Documentation

- [docs/SPEC.md](docs/SPEC.md): build specification, the source of truth
- [AGENTS.md](AGENTS.md): who builds what, in which order, and the git workflow
- [docs/](docs/README.md): implementation plan, requirements, decisions and devlog
- [docs/demo.html](docs/demo.html): interactive demo of the idea (download and open in a browser)

## Branching

`main` always holds the stable version. New work goes on a branch created from `main` (`phase/<n>-<name>`, `feat/…`, `fix/…`, `docs/…`, `chore/…`) and is merged back through a pull request once it works and is reviewed. Stable points are tagged `m1-phase-<n>`. Details: [AGENTS.md section 3](AGENTS.md#3-git-workflow).
