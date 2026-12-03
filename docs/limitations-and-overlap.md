# Limitations and overlap

## Overlap with upstream (checked 3 Dec 2026)

- Issue [#11](https://github.com/hyperliquid-dev/hyper-evm-lib/issues/11): cancellation not implemented, no comments. Adjacent: it asks for the behaviour, this patch only makes its absence visible.
- PR [#34](https://github.com/hyperliquid-dev/hyper-evm-lib/pull/34): encoders and natspec, adds kind 14. It rewrites `executeRawAction` and `sendRawAction` (`uint24 kind` becomes `bytes4 action`), the two functions this patch touches. If it merges first, this patch needs a mechanical rebase.
- PR [#38](https://github.com/hyperliquid-dev/hyper-evm-lib/pull/38) (`setOraclePx`) and PR [#39](https://github.com/hyperliquid-dev/hyper-evm-lib/pull/39) (action 17 encoder): no overlap in the changed code.
- A text search of upstream issues and PRs for "unsupported", "unimplemented", "silently", "strict" and "noop" found nothing proposing explicit unsupported-action handling.
- Forks with unique commits and the `support-outcome-markets` branch do not touch dispatch handling.

## Limitations

1. `HyperCore.isActionSimulated` duplicates the dispatcher's branches. A unit test pins the set, but a dispatcher change needs a matching edit.
2. The guard covers `sendRawAction` only. `CoreWriterSim.enqueueAction` is deliberately outside it (`test_strict_doesNotGuardDirectEnqueueAction`).
3. Only the `RawAction` event of one dispatched kind (spot send, empty payload) is asserted, and only to show strict mode does not change it.
4. The full upstream suite was not run, and fork-dependent tests were not attempted. Only `OfflineTest` and the new tests ran.
5. Existing no-assertion upstream tests (add API wallet, approve builder fee, cancel, set abstraction) were not converted. They would fail under strict mode if it were switched on globally (INFERRED, not run).
6. Matrix rows 2 to 7 and 13 record dispatch only; their fidelity was not reviewed.
7. The evidence is one run on one machine (`logs/reproduction.txt`).
8. No maintainer has been contacted. Nothing here implies endorsement or acceptance.
