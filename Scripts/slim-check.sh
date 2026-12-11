#!/bin/bash
# Slim UI check, to run after merging upstream: builds, runs the tests, then drives the debug build with real clicks
# on throwaway repositories and checks that the slim interface still answers.
#
#   Scripts/slim-check.sh              everything
#   Scripts/slim-check.sh --no-tests   the build and the clicks only
#
# The tests run without the user's global git config, whose ignore rules fail some of them. The debug build's
# preferences (the "Dif" domain) are put back as they were.
set -uo pipefail
cd "$(dirname "$0")/.."

echo "==> build"
swift build 2>&1 | grep -E "error:" && exit 1

if [ "${1:-}" != "--no-tests" ]; then
    echo "==> tests"
    # The last summary is the whole run's; the per-suite ones before it would hide a failure elsewhere.
    TESTLOG="$(mktemp)"
    GIT_CONFIG_GLOBAL=/dev/null XDG_CONFIG_HOME="$(mktemp -d)" swift test > "$TESTLOG" 2>&1
    status=$?
    grep -E "error: -\[" "$TESTLOG" | sort -u
    grep -E "Executed [0-9]+ tests, with" "$TESTLOG" | tail -1
    rm -f "$TESTLOG"
    [ "$status" = 0 ] || { echo "==> tests failed"; exit 1; }
fi

WORK="$(mktemp -d)"
PREFS="$WORK/prefs.plist"
defaults export Dif "$PREFS" 2>/dev/null || rm -f "$PREFS"
restore() { defaults delete Dif 2>/dev/null; [ -f "$PREFS" ] && defaults import Dif "$PREFS"; rm -rf "$WORK"; }
trap restore EXIT

for name in app lib; do
    repo="$WORK/$name"
    mkdir -p "$repo"
    git -C "$repo" init -q
    printf 'one\ntwo\n' > "$repo/$name.txt"
    printf 'same\n' > "$repo/clean.txt"
    git -C "$repo" add . && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm init
    printf 'one\nTWO\n' > "$repo/$name.txt"
done

failures=0
# check <name> <actions> <expected text in the state line>
# DIF_DELAY: the first launch after a build settles slowly, and a click 1.2 s in sometimes missed the dropdown. A
# check that fails is run once more, so that only one that fails twice counts.
run() {
    DIF_DELAY=2 DIF_SIZE=1100x700 DIF_ACTIONS="$2;selection" DIF_SNAPSHOT="$WORK/$1.png" .build/debug/Dif "$WORK/app" "$WORK/lib" > "$WORK/$1.log" 2>&1
    grep -q -- "$3" "$WORK/$1.log"
}
check() {
    local log="$WORK/$1.log"
    if run "$@" || run "$@"; then
        echo "ok    $1"
    elif [ "${4:-}" = soft ]; then
        echo "warn  $1: expected '$3' (a click a window that is not key swallows; is another app in front?)"
    else
        echo "FAIL  $1: expected '$3', got: $(grep -o 'popup=[^ ]*\|tab=[^ ]*\|file=[^ ]*\|unified=[^ ]*' "$log" | tr '\n' ' ')"
        failures=$((failures + 1))
    fi
}

echo "==> clicks (1100 x 700 window, points from its top left)"
check opens         "memory"                                "file=app.txt"
check project-menu  "click:115,19"                          "popup=Optional(DifKit.Popup.projects)"
# Soft: the runs never take focus from the user, and with another app in front the window is not key, so the row
# takes the click as the one that would bring it forward. arrow-return below picks a project by the keyboard.
check pick-project  "click:115,19;move:200,142;click:200,142" "file=lib.txt" soft
check branch        "click:200,19"                          "popup=Optional(DifKit.Popup.gitGraph)"
check log-tab       "click:110,57"                          "tab=log"
check diff-header   "click:889,19"                          "unified=true"
check switch-keys   "key:ctrl+cmd+s"                        "popup=Optional(DifKit.Popup.projects)"
# The arrows only move the highlight in the dropdown; Return picks.
check arrow-stays   "key:ctrl+cmd+s;key:down;key:down"      "file=app.txt"
check arrow-return  "key:ctrl+cmd+s;key:down;key:down;key:return" "file=lib.txt"
# The search offers the changed files only, and from the Log goes back to the Changes list for the diff.
check search-diff   "click:110,57;quick:app;quickpick:0" "tab=changes browsed=app.txt"
check search-clean  "quick:clean;quickstate"           "items=\[\]"
check settings      "key:cmd+,"                             "popup=Optional(DifKit.Popup.settings)"

[ "$failures" = 0 ] && echo "==> all good" || { echo "==> $failures failed (screenshots were in $WORK)"; exit 1; }
