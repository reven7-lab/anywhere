# anywhere

## Communication

Chat replies use Chinese (简体中文).

## Ponytail

All coding tasks load the `ponytail` skill.

## TDD

All coding tasks follow TDD. Local `herdr-core` integration tests use the host-installed `herdr-core` inside an isolated temporary directory — see `docs/testing.md`.

## Conventions

@docs/conventions.md

## UI & Aesthetic Design

All UI tasks load the `ui-ux-pro-max` skill and follow `docs/design-system.md`.

## Release Security Gate

Before tagging, building release APKs, or publishing a release, complete the mandatory code security, supply-chain, telemetry, and backdoor review — run `scripts/verify-release-security.sh` and follow `docs/release-security.md`.

## Agent skills

### Issue tracker

GitHub issues in this repo, driven by the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Uses the five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
