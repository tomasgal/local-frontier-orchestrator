# LFO v9.7.4.4 release candidate

Runtime contract **v9.7.4**. The operator accepted M09 including the CLI and M10 on MS1. [Engineering evidence](research/G23-M09-M10.md) records incomplete recall, language artifacts and the limits of the measurements. Core deployment and hardware-specific performance remain unverified.

## Changes since v9.7.4.3

- L1 tracks the current task and explicit decisions. L2 validates semantic deltas against current user evidence and retains selected typed facts in SQLite. An answer alone does not confirm a write.
- L3 reuses scoped associations and software definitions in the existing SurrealDB graph. L4 retains research admission. The self-manifest describes design. Check /version and runtime status for the actual build, model and available components.
- /clear resets the working conversation and executive state. Previously stored knowledge remains eligible for scoped retrieval. Raw logs may remain. Keep logs, credentials and snapshots private.
- EFCM manages context across layers. ARL and G2/CES have separate controls. In /config under Generation, TurnBudgetSec defaults to 90 seconds when absent. Recovery shares the remaining time. Complex turns retain 180 seconds. Thinking and Research keep their own budgets.
- Compatible resident models can be reused. The CLI adds a status panel, a shared wait indicator, history navigation and /cl, /re and /ex aliases.
- Runtime packaging lists dependencies explicitly. Research corpora, experimental runners and developer-only launchers remain outside the ZIP.

## Distribution

A failed KKM branch or turn timeout no longer marks the entire endpoint offline for the session. Explicit session routing remains in force. See the matching distribution commit for the replacement hashes and installation commands. Discard earlier unpublished packages.

## Rollback to v9.7.4.3

Record the private cold snapshot path printed during upgrade. If the upgrade fails before the state update, the wrapper attempts automatic restoration. For manual recovery close LFO, stop only its bound database and retain a separate copy of the current installation. Move app, config and launch aside. Copy original-app from the same snapshot back as app and restore its matching config and launch directories. Preserve current data, model files and runtime binaries. Reconcile any subsequent credential changes before startup. Do not overwrite newer memory with the snapshot. Confirm /version, the original profile and database bindings. The older build does not expose new graph features.
