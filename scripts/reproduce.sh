#!/usr/bin/env bash
# Reproduces the evidence in this repository from a fresh pinned upstream clone.
# Usage: scripts/reproduce.sh [WORKDIR]   (default: a new temp directory)
# Needs: git, forge (the logs record the version used), network access to clone and fetch two submodules.
# Output is plain text; paths of the working directories are printed as $WORK and $EVID.
set -u
EVID=$(cd "$(dirname "$0")/.." && pwd)
WORK=${1:-$(mktemp -d)}
BASE=4eb7ab044d0a368e0c01ec5b38d5ea48a3e3b427
PATCH="$EVID/patch/explicit-unsupported-actions.patch"
FAILS=0

say() { printf '%s\n' "$*" | sed -e "s#$WORK#\$WORK#g" -e "s#$EVID#\$EVID#g"; }
# run <label> <cmd...>: prints the command, filtered output, and the exit code in $RC
run() {
  say "\$ $*"
  OUT=$("$@" 2>&1); RC=$?
  printf '%s\n' "$OUT" | grep -E '^\[(PASS|FAIL)|^Suite result|^Ran [0-9]+ tests|Compiler run|Error \(|^Error:|Logs:|^  (cancel|control)' \
    | sed -e "s#$WORK#\$WORK#g" -e "s#$EVID#\$EVID#g"
  say "EXIT $RC"
}
check() { # check <description> <condition-exit-code>
  if [ "$2" -eq 0 ]; then say "CHECK OK: $1"; else say "CHECK FAILED: $1"; FAILS=$((FAILS+1)); fi
}
has() { printf '%s\n' "$OUT" | grep -q -- "$1"; }

say "## environment"
say "date_utc: $(date -u +%Y-%m-%dT%H:%MZ)"
say "os: $(uname -sm)"
forge --version | head -1 | sed 's/^/forge: /'
say "patch_sha256: $(shasum -a 256 "$PATCH" | cut -d' ' -f1)"

say "## fresh pinned checkout"
git clone -q https://github.com/hyperliquid-dev/hyper-evm-lib.git "$WORK/base" || exit 2
cd "$WORK/base" && git checkout -q "$BASE" && git submodule update --init -q || exit 2
say "upstream_commit: $(git rev-parse HEAD)"
say "submodules: $(git submodule status | awk '{print $1" "$2}' | tr '\n' ';')"
cp -R "$WORK/base" "$WORK/patched"

say "## patch application"
cd "$WORK/patched" && git apply --check "$PATCH"; say "git apply --check EXIT $?"
git apply "$PATCH"; RC=$?; say "git apply EXIT $RC"; check "patch applies" $RC
git -C "$WORK/patched" apply --stat "$PATCH" | tail -1 | sed 's/^/  /'

say "## RED: unmodified baseline, behavioural test (expect 1 pass, 2 fail on assertions, not compile errors)"
cd "$WORK/base"; cp "$EVID/tests/UnsupportedActionRedGreen.t.sol" test/unit-tests/
run forge test --match-path test/unit-tests/UnsupportedActionRedGreen.t.sol
[ $RC -ne 0 ]; check "baseline exits nonzero" $?
has "cancel was accepted in strict mode"; check "baseline fails on 'cancel was accepted in strict mode'" $?
has "strict-mode setter not present"; check "baseline fails on 'strict-mode setter not present'" $?
has "Suite result: FAILED. 1 passed; 2 failed"; check "baseline summary is 1 passed; 2 failed" $?
! has "Compiler run failed"; check "no compile failure on baseline" $?

say "## original behaviour on the unpatched tree: cancel has no effect"
cp "$EVID/tests/CancelRepro.t.sol" test/unit-tests/
run forge test --match-path test/unit-tests/CancelRepro.t.sol -vv
[ $RC -eq 0 ]; check "cancel repro exits 0" $?
has "4 passed; 0 failed"; check "cancel repro: 4 passed" $?

say "## GREEN: patched tree, same red/green file"
cd "$WORK/patched"; cp "$EVID/tests/UnsupportedActionRedGreen.t.sol" test/unit-tests/
run forge test --match-path test/unit-tests/UnsupportedActionRedGreen.t.sol
[ $RC -eq 0 ] && has "3 passed; 0 failed"; check "patched: 3 passed" $?

say "## patched: new tests and existing offline regression"
run forge test --match-path test/unit-tests/UnsupportedActionTest.t.sol
[ $RC -eq 0 ] && has "14 passed; 0 failed"; check "UnsupportedActionTest: 14 passed" $?
run forge test --match-path test/unit-tests/OfflineTest.t.sol
[ $RC -eq 0 ] && has "5 passed; 0 failed"; check "OfflineTest: 5 passed" $?

say "## MUTANT A: strict check removed from sendRawAction"
F=test/simulation/CoreWriterSim.sol; cp $F "$WORK/orig.sol"
perl -0pi -e 's/if \(strictUnsupportedActions && !_hyperCore\.isActionSimulated\(kind\)\) \{\s*revert ActionNotSimulated\(kind\);\s*\}//' $F
grep -c "revert ActionNotSimulated" $F | sed 's/^/revert sites left: /'
run forge test --match-path test/unit-tests/UnsupportedActionTest.t.sol
[ $RC -ne 0 ]; check "mutant A is detected (nonzero exit)" $?
for t in test_strict_cancelByCloid_revertsAtSendBoundary test_strict_withRevertOnFailure_rejectsAtSend_notAtNextBlock test_strict_rejectionIsNotCountedAsExpectedFailure; do
  has "FAIL.*$t"; check "mutant A fails $t" $?
done
cp "$WORK/orig.sol" $F

say "## MUTANT B: revert moved into the executor, enqueue check removed"
perl -0pi -e 's/if \(strictUnsupportedActions && !_hyperCore\.isActionSimulated\(kind\)\) \{\s*revert ActionNotSimulated\(kind\);\s*\}//' $F
H=test/simulation/HyperCore.sol; cp $H "$WORK/origh.sol"
perl -0pi -e 's/(function executeRawAction\(address sender, uint24 kind, bytes calldata data\) public payable \{)/$1\n        if (CoreWriterStrictProbe(0x3333333333333333333333333333333333333333).strictUnsupportedActions() \&\& !isActionSimulated(kind)) revert("mutant");/' $H
printf '\ninterface CoreWriterStrictProbe { function strictUnsupportedActions() external view returns (bool); }\n' >> $H
run forge test --match-path test/unit-tests/UnsupportedActionTest.t.sol
[ $RC -ne 0 ]; check "mutant B is detected (nonzero exit)" $?
has "FAIL.*test_strict_withRevertOnFailure_rejectsAtSend_notAtNextBlock"; check "mutant B fails the revertOnFailure test" $?
cp "$WORK/orig.sol" $F; cp "$WORK/origh.sol" $H

say "## restored tree"
run forge test --match-path test/unit-tests/UnsupportedActionTest.t.sol
[ $RC -eq 0 ] && has "14 passed; 0 failed"; check "restored: 14 passed" $?
git status --short | sed 's/^/  /'

say "## summary"
say "failed checks: $FAILS"
exit $FAILS
