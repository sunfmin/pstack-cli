#!/bin/sh
# Runs the command it is given, then fails when the run left entries in /tmp
# named pstack-* and owned by this user, naming each. Every scratch directory
# a test or the tool makes is made there (MoonBit's @fs.tmpdir writes to /tmp/
# on Unix, whatever TMPDIR says) and is removed when its test or command ends:
# a test through its Scratch (cmd/main/scratch_wbtest.mbt).
#
# @fs.tmpdir names an entry <prefix>.<pid>.<hex>, the pid its maker's: one
# whose maker still runs is another run's (a gate beside this one), not
# counted. The command's own exit status wins over a leak's.
set -u
list() {
    find /tmp/ -maxdepth 1 -name 'pstack-*' -user "$(id -un)" 2>/dev/null | sort
}
before=$(list)
status=0
"$@" || status=$?
leaks=$(list | BEFORE="$before" awk '
    BEGIN { n = split(ENVIRON["BEFORE"], b, "\n"); for (i = 1; i <= n; i++) seen[b[i]] = 1 }
    $0 != "" && !seen[$0]' | while read -r entry; do
    pid=$(printf '%s\n' "$entry" | sed -n 's/.*\.\([0-9][0-9]*\)\.[0-9a-f][0-9a-f]*$/\1/p')
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        continue
    fi
    printf '%s\n' "$entry"
done)
if [ -n "$leaks" ]; then
    echo "tmp-leaks: \`$*\` left $(printf '%s\n' "$leaks" | wc -l | tr -d ' ') entries in /tmp; remove each where it is made (a test: Scratch::dir, then defer scratch.remove()):" >&2
    printf '%s\n' "$leaks" >&2
    [ "$status" -ne 0 ] || status=1
fi
exit "$status"
