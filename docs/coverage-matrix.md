# CoreWriter action coverage (hyper-evm-lib `4eb7ab0`)

Four separate questions per action. A dispatch branch alone is not labelled "supported".

- Encoder: `src/CoreWriterLib.sol` has a function that builds the action.
- Dispatched: `test/simulation/HyperCore.sol` `executeRawAction` has a branch for the kind. This set is pinned by `test_isActionSimulated_matchesDispatcherSet`.
- Behaviour modelled: a reading of the source, not a protocol claim.
- Effect checked: an assertion in this repository's tests that something changed.

| Id | Action | Encoder | Dispatched | Behaviour modelled (source reading) | Effect checked here |
|---|---|---|---|---|---|
| 1 | Limit order | yes | yes | Spot: marketable fills at spot price, non-marketable rests until price crosses. Perp: marketable fills at mark price for non-isolated positions; non-marketable perp orders are discarded; isolated positions do nothing. TIF is never read; cloid is stored but unused | spot only (`OfflineTest`, resting-order control) |
| 2 | Vault transfer | yes | yes | vault equity multiplier present; not reviewed in detail | no |
| 3 | Token delegate | yes | yes | not reviewed in detail | no |
| 4 | Staking deposit | yes | yes | not reviewed in detail | no |
| 5 | Staking withdraw | yes | yes | seven-day queue in `processStakingWithdrawals` | no |
| 6 | Spot send | yes | yes | not reviewed in detail | no |
| 7 | USD class transfer | yes | yes | not reviewed in detail | no |
| 8 | Finalize EVM contract | yes | no | none | strict mode reverts, kind 8 (via the every-undispatched-kind test) |
| 9 | Add API wallet | yes | no | none | strict mode reverts, kind 9 (same) |
| 10 | Cancel by oid | yes | no | none; no oid exists in the model | strict reverts, kind 10; default mode: no-op for an arbitrary id |
| 11 | Cancel by cloid | yes | no | none; only spot orders rest | strict reverts, kind 11; default mode: order still fills after a cancel with its own cloid |
| 12 | Approve builder fee | yes | no | none | strict mode reverts, kind 12 (same) |
| 13 | Send asset | yes | yes | not reviewed in detail | no |
| 14 | Reflect EVM supply change | no (open PR #34) | no | none | strict mode reverts, kind 14 |
| 15 | Borrow / lend | yes | no | none | strict mode reverts, kind 15 |
| 16 | Set abstraction | yes | no | none | strict reverts, kind 16 |
| 17 | Outcome operation | no (open PR #39) | no | none on `main`; branch `support-outcome-markets` has simulator work, not reviewed | strict mode reverts, kind 17 |

Kinds 0 and 18 to 20 are not defined actions; strict mode reverts for them too.

"Dispatched" says nothing about fidelity. Whether rows 1 to 7 and 13 behave like HyperCore is outside this contribution. Several existing upstream tests (add API wallet, approve builder fee, cancel, set abstraction) assert no effect, so they pass regardless.
