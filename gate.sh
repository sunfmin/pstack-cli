#!/bin/sh
# This tool owns its gate, including scripts/tmp-leaks.sh. Bring over
# changes to tide-cli's skeleton by hand.
set -eu
cd "$(dirname "$0")"
start=$(date +%s)
# The toolchain MoonBit's default channel offers now, whatever the PATH of
# the shell that started it: scripts/moon-path finds or installs it, and
# fails unless it prints exactly the pair the channel names. Every step
# below runs on that one pair, which the gate names first.
. scripts/moon-path
echo "gate: $TIDE_CLI_MOON, moonc $TIDE_CLI_MOONC" >&2

moon fmt --check
# A warning is an error: a table's missing variant fails here.
moon check --deny-warn --target native
# The pure packages' contracts, alone, before the tests.
moon prove
# Check each C stub as the Windows release build reads it. A POSIX-only
# header or call outside an `#ifndef _WIN32` block fails here.
scripts/posix-only.sh
# Every scratch directory a test makes is gone after: one the tests leave
# (its maker ended) fails here, named (scripts/scratch-left.sh). They make
# them in a directory of this gate's own, so what a run beside it leaves,
# killed, is not counted.
# Those an earlier run left, ended by a signal (its limit) before its tests'
# defers ran, are removed first, and this run's as it ends, however it ends.
scripts/scratch-left.sh sweep
TIDE_CLI_SCRATCH=$(scripts/scratch-left.sh run)
export TIDE_CLI_SCRATCH
# Stop helpers and compilers that could keep writing to the checkout
# after the gate ends, even those in another session or process group.
# The watcher keeps checking for 5 s after a signal. SIGKILL runs no trap.
watcher=$(scripts/procs-left.sh watch "$TIDE_CLI_SCRATCH" $$)
trap 'ended=$?; [ "$ended" -ge 128 ] || kill "$watcher" 2>/dev/null; scripts/procs-left.sh end "$TIDE_CLI_SCRATCH" $$ "$watcher"; scripts/scratch-left.sh sweep "$TIDE_CLI_SCRATCH"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
# slimfit runs the tests, including the real binary's, and checks the
# change against its baseline. Fail if the binary leaves directories in /tmp.
scripts/tmp-leaks.sh slimfit check
scripts/scratch-left.sh check
# Check the release build and formula in a temporary directory first.
# This refreshes the version stamp so moon can reuse the build of cmd/main.
scripts/require-version.sh sendoff 0.1.0
sendoff check
packaging/release.sh dry
moon build --target native --release
# The documents, each under its kind and within its budget.
docfit check
# Every tie truefit judges without the real system, in one run (`truefit
# check --help`): each stand-in found, under tests/standins/ or a directory
# truefit.toml's `[contract] standins` adds, declared and answering its
# cases; each promise an ADR makes checked by its test. A tool with neither
# passes. Version 0.1.44 introduced `check`.
truefit_said=$(truefit --version 2>&1) || truefit_said="no truefit: $truefit_said"
truefit_has=$(printf '%s\n' "$truefit_said" | sed -n 's/^truefit \([0-9]*\.[0-9]*\.[0-9]*\).*/\1/p')
if [ "$(printf '%s\n' 0.1.44 "$truefit_has" | sort -t. -k1,1n -k2,2n -k3,3n | sed -n 1p)" != 0.1.44 ]; then
    echo "gate: the step that judges truefit.toml needs truefit 0.1.44 or newer, and this is: $truefit_said. Upgrade it: brew upgrade sunfmin/tap/truefit (or brew install sunfmin/tap/truefit)." >&2
    exit 1
fi
truefit check
# Check every declared model and its traces in this gate.
if grep -q '^[[:space:]]*\[\[model\]\]' truefit.toml; then
    truefit model >/dev/null
fi
echo "gate: green in $(( $(date +%s) - start ))s" >&2
