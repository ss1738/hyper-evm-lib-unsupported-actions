# hyper-evm-lib: explicit handling of unimplemented simulator actions

A proposed, opt-in change to the test simulator in [hyperliquid-dev/hyper-evm-lib](https://github.com/hyperliquid-dev/hyper-evm-lib), with the tests and logs behind it. This is a testing-library change. It is not a HyperCore vulnerability, and it implements no missing action.

Upstream base: `4eb7ab044d0a368e0c01ec5b38d5ea48a3e3b427` (`main`, merge of PR #37). Status: prototype, not submitted upstream.

## Observed behaviour

`CoreWriterLib` has encoders for 15 CoreWriter actions. The simulator's `HyperCore.executeRawAction` dispatches 8 of them (kinds 1 to 7 and 13). Any other kind is queued and then falls through the end of the function. `CoreWriterSim.executeQueuedActions` calls the executor with a low-level `call` and keeps only the boolean, so the action is counted as successful.

`logs/cancel-repro.out.txt` shows the consequence. A spot order rests, a cancel is sent (once by cloid using the order's own cloid, once by oid), the price then crosses, and the order still fills. With `revertOnFailure` on, nothing reverts. With `nextBlock(true)` the cancel is not counted as a failure (`test_cancel_reportedAsSuccess`). A test author who sends an unimplemented action sees a green test whether or not the action does anything.

The oid case only shows that an unknown id is ignored. The cloid case is the stronger one because the cloid matches the resting order.

## The change

`patch/explicit-unsupported-actions.patch` (4 files, +191 lines, no deletions):

- `CoreWriterSim.strictUnsupportedActions`, default `false`, with `setStrictUnsupportedActions(bool)` and a `CoreSimulatorLib` wrapper.
- When `true`, `sendRawAction` reverts with `ActionNotSimulated(uint24 kind)` for a kind the simulator does not dispatch.
- `HyperCore.isActionSimulated(uint24)`, a pure predicate listing the dispatched kinds.
- `test/unit-tests/UnsupportedActionTest.t.sol`, 10 tests.

When the flag is off, no action changes behaviour. The revert is raised at enqueue time on purpose: a revert inside the queued execution is swallowed by the low-level call unless `revertOnFailure` is set, and under `nextBlock(true)` it would be counted as the expected failure. The revert sent from `sendRawAction` happens inside the caller's own transaction, so the test sees it directly. In the mutation log, moving the revert into the executor (mutant B) fails 6 of 10 tests.

The error means only that this test library has no handler for the kind. It does not say what HyperCore does with that action.

## What it leaves unsupported

- Every undispatched action is still unimplemented. Strict mode only makes that visible.
- "Dispatched" is not "faithful". Kinds 1 to 7 and 13 have a branch; their behaviour was not reviewed here beyond spot orders. See `docs/coverage-matrix.md`.
- Strict mode is a test-library rule applied at enqueue time. It can reject a call that a real deployment would send, because this repository makes no claim about how HyperCore handles these actions. It is a signal to the test author, not a verdict.
- It is not a guarantee against false positives in tests: a test that never calls the action, or that asserts nothing, is unaffected.

More in `docs/limitations-and-overlap.md`, including overlap with upstream issue #11 and PRs #34, #38, #39.

## Reproduce

Needs Foundry (logs were produced with forge 1.7.1, solc 0.8.33) and network access only to fetch the two submodules. The new tests are written to run offline (`setUseRealL1Read(false)`).

```sh
git clone https://github.com/hyperliquid-dev/hyper-evm-lib.git && cd hyper-evm-lib
git checkout 4eb7ab044d0a368e0c01ec5b38d5ea48a3e3b427
git submodule update --init
EVID=/path/to/this/repo

# Baseline: red test on unmodified upstream
cp $EVID/tests/UnsupportedActionRedGreen.t.sol test/unit-tests/
forge test --match-path test/unit-tests/UnsupportedActionRedGreen.t.sol
# expected: 1 passed, 2 failed (cancel accepted in strict mode; setter absent)  -> logs/red-baseline.txt

# Same file on the patched tree
git apply $EVID/patch/explicit-unsupported-actions.patch
forge test --match-path test/unit-tests/UnsupportedActionRedGreen.t.sol
# expected: 3 passed                                                             -> logs/green-prototype.txt

# Patch tests and existing offline regression
forge test --match-path test/unit-tests/UnsupportedActionTest.t.sol
forge test --match-path test/unit-tests/OfflineTest.t.sol
# expected: 10 passed, then 5 passed                                              -> logs/prototype-tests.txt

# Original behaviour (run on the unpatched tree: git stash -u, or a fresh checkout)
cp $EVID/tests/CancelRepro.t.sol test/unit-tests/
forge test --match-path test/unit-tests/CancelRepro.t.sol -vv
# expected: 4 passed, base balance increases after the "cancel"                   -> logs/cancel-repro.out.txt
```

`tests/UnsupportedActionRedGreen.t.sol` uses only low-level calls so the same file compiles on both trees. It is evidence, not part of the patch.

## Evidence and provenance

| File | What it shows | Produced |
|---|---|---|
| `logs/red-baseline.txt` | red test on unmodified `4eb7ab0` | forge 1.7.1, 2 Dec 2026 (UTC), macOS arm64 |
| `logs/green-prototype.txt` | same file on patched tree, 3/3 pass | same environment |
| `logs/prototype-tests.txt` | `UnsupportedActionTest` 10/10, `OfflineTest` 5/5 | same |
| `logs/mutants.txt` | mutant A (check removed) fails 4 tests; mutant B (revert moved into the executor) fails 6; restored tree passes 10 | same |
| `logs/cancel-repro.out.txt` | cancel-by-cloid and by-oid have no effect | same |
| `logs/env.txt` | tool versions, base commit | same |

The commands above were reconstructed from the test paths; the logs themselves do not record the command line. The logs have not been re-run from this repository's instructions. The patch itself was checked to apply cleanly to a fresh clone of the pinned base with `git apply --check`.

## Licence

MIT, see `LICENSE`. The patch and test files include context from, and extend, hyper-evm-lib (MIT, Copyright (c) 2025 Obsidian Audits).
