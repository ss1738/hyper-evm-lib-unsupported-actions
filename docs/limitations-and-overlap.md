# Limitations and overlap

## Overlap with upstream (checked 3 Dec 2026)

- Issue [#11](https://github.com/hyperliquid-dev/hyper-evm-lib/issues/11): cancellation not implemented, no comments. Adjacent: it asks for the behaviour, this patch only makes its absence visible.
- PR [#34](https://github.com/hyperliquid-dev/hyper-evm-lib/pull/34): encoders and natspec, adds kind 14. It rewrites `executeRawAction` and `sendRawAction` (`uint24 kind` becomes `bytes4 action`), the two functions this patch touches. If it merges first, this patch needs a mechanical rebase.
- PR [#38](https://github.com/hyperliquid-dev/hyper-evm-lib/pull/38) (`setOraclePx`) and PR [#39](https://github.com/hyperliquid-dev/hyper-evm-lib/pull/39) (action 17 encoder): no overlap in the changed code.
- A text search of upstream issues and PRs for "unsupported", "unimplemented", "silently", "strict" and "noop" found nothing proposing explicit unsupported-action handling.
- Forks with unique commits and the `support-outcome-markets` branch do not touch dispatch handling.

## Limitations

1. `HyperCore.isActionSimulated` duplicates the dispatcher's branches. A unit test pins the set, but a dispatcher change needs a matching edit.
2. The check lives in `sendRawAction`. Calling `CoreWriterSim.enqueueAction` directly bypasses it (read from the source; not covered by a test).
3. Strict mode combined with `revertOnFailure` is tested only for a supported action (`test_strict_supportedControl_stillWorks`), not for an unsupported one.
4. The unit tests do not assert the `RawAction` event for dispatched kinds, only that they enqueue.
5. The full upstream suite was not run, and fork-dependent tests were not attempted. Only `OfflineTest` and the new tests ran.
6. Existing no-assertion upstream tests were not converted. They would fail under strict mode if it were switched on globally (INFERRED, not run).
7. Matrix rows 2 to 7 and 13 record dispatch only; their fidelity was not reviewed.
8. `forge fmt` was not applied.
9. The logs were produced once, on one machine, and have not been re-run from this repository's README.
10. No maintainer has been contacted. Nothing here implies endorsement or acceptance.
