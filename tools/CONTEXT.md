# Development and verification workflow

## Inputs

- Working files come from the owning contract in [AGENTS.md](../AGENTS.md).
- Read the affected entries in the [regression ledger](../docs/regression-ledger.md) before changing a guarded path. Use [test tooling](tests/README.md) to locate checks.

## Process

1. For non-trivial changes, map affected files and symbols first. Delegate independent investigation, implementation, and verification to subagents where possible. Announce file ownership and assign one editor per file. The coordinator owns the contract, architecture, and acceptance.
2. Inspect current callers, keep edits narrow, preserve unexpected local changes, and reuse established implementations. Regenerate derived files with their generators.
3. Review the diff before integrating. Exercise the affected path and use the owning contract for component-specific verification.

## Outputs

Put fixes in the owning component and derived output at the path its consumers already use. Update the [project README](../README.md) and affected [guardrails](../docs/CONTEXT.md) in the same change when architecture or regression behavior changes. Keep measured evidence and reproducible commands in the regression ledger.

## Check

Run `python3 tools/test_suite.py` before each commit. Use the [release gates](../docs/maintenance/releases.md#release-gates) for releases and flash-to-car. Report actual checks and unverified behavior at handoff. Subagent reports name files touched, decisions, evidence, and remaining risks.
