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
    GIT_CONFIG_GLOBAL=/dev/null XDG_CONFIG_HOME="$(mktemp -d)" swift test 2>&1 | grep -E "error: -\[|Executed [0-9]+ tests, with" | sort -u | tail -5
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
    git -C "$repo" add . && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm init
    printf 'one\nTWO\n' > "$repo/$name.txt"
done

failures=0
# check <name> <actions> <expected text in the state line>
check() {
    local log="$WORK/$1.log"
    DIF_SIZE=1100x700 DIF_ACTIONS="$2;selection" DIF_SNAPSHOT="$WORK/$1.png" .build/debug/Dif "$WORK/app" "$WORK/lib" > "$log" 2>&1
    if grep -q -- "$3" "$log"; then
        echo "ok    $1"
    else
        echo "FAIL  $1: expected '$3', got: $(grep -o 'popup=[^ ]*\|tab=[^ ]*\|file=[^ ]*\|unified=[^ ]*' "$log" | tr '\n' ' ')"
        failures=$((failures + 1))
    fi
}

echo "==> clicks (1100 x 700 window, points from its top left)"
check opens         "memory"                                "file=app.txt"
check project-menu  "click:115,19"                          "popup=Optional(DifKit.Popup.projects)"
check pick-project  "click:115,19;move:200,142;click:200,142" "file=lib.txt"
check branch        "click:200,19"                          "popup=Optional(DifKit.Popup.gitGraph)"
check log-tab       "click:110,57"                          "tab=log"
check diff-header   "click:889,19"                          "unified=true"
check switch-keys   "key:ctrl+cmd+s"                        "popup=Optional(DifKit.Popup.projects)"
check settings      "key:cmd+,"                             "popup=Optional(DifKit.Popup.settings)"

[ "$failures" = 0 ] && echo "==> all good" || { echo "==> $failures failed (screenshots were in $WORK)"; exit 1; }
