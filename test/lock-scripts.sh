#!/bin/sh
# archminimal-lock and archminimal-supervise against stand-ins for qs, hyprlock, hyprctl,
# systemctl, notify-send, logger and sleep (ADR-0013). Run by `make lint`; needs no desktop.
# shellcheck disable=SC2016  # the stand-ins are written single-quoted on purpose
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
bad() { echo "  FAIL $*"; fail=1; }

stub() { printf '#!/bin/sh\n%s\n' "$2" > "$T/bin/$1" && chmod 755 "$T/bin/$1"; }
setup() {
    rm -rf "${T:?}/bin" "$T/log" "$T/alive" && mkdir -p "$T/bin" && : > "$T/log"
    stub logger      'echo "logger $*" >> "'"$T"'/log"'
    stub notify-send 'echo "notify $*" >> "'"$T"'/log"'
    stub systemctl   'echo "systemctl $*" >> "'"$T"'/log"'
    stub sleep       ':'
    stub pgrep       '[ -e "'"$T"'/hyprlock-up" ]'
}
lock() { PATH="$T/bin:$PATH" sh "$here/bin/archminimal-lock" "$@" > /dev/null 2>&1; }

# the shell locks and confirms on its third answer
setup; rm -f "$T/hyprlock-up"
stub qs 'case "$*" in *isSecure*) n=$(cat "'"$T"'/n" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "'"$T"'/n"; [ $n -ge 3 ] && echo true || echo false ;; esac'
stub hyprlock 'echo hyprlock >> "'"$T"'/log"'
lock suspend; rc=$?
[ $rc = 0 ] || bad "confirmed lock exited $rc"
grep -q '^systemctl suspend' "$T/log" || bad "no suspend after a confirmed lock"
grep -q hyprlock "$T/log" && bad "hyprlock started although the shell confirmed"

# the shell doesn't answer: hyprlock starts and stays up
setup; rm -f "$T/hyprlock-up"
stub qs 'exit 1'
stub hyprlock 'touch "'"$T"'/hyprlock-up"'
lock; rc=$?
[ $rc = 0 ] || bad "hyprlock fallback exited $rc"
grep -q 'trying hyprlock' "$T/log" || bad "fallback not logged"

# neither locks: no suspend, and the message says so
setup; rm -f "$T/hyprlock-up"
stub qs 'exit 1'
stub hyprlock 'exit 1'
lock suspend; rc=$?
[ $rc = 1 ] || bad "failed lock exited $rc"
grep -q '^systemctl' "$T/log" && bad "suspended without a lock"
grep -q 'notify .*Not suspending' "$T/log" || bad "no 'Not suspending' message"

lock nonsense; [ $? = 2 ] || bad "an unknown argument was accepted"

# supervise: runs again while the compositor lives, backing off, and stops when it's gone
setup
touch "$T/alive"
stub hyprctl '[ -e "'"$T"'/alive" ]'
stub prog 'n=$(cat "'"$T"'/runs" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "'"$T"'/runs"; [ $n -lt 3 ] || rm -f "'"$T"'/alive"; exit 7'
stub sleep 'echo "sleep $*" >> "'"$T"'/log"'
PATH="$T/bin:$PATH" sh "$here/bin/archminimal-supervise" prog > /dev/null 2>&1
[ "$(cat "$T/runs")" = 3 ] || bad "supervise ran prog $(cat "$T/runs") times, wanted 3"
[ "$(grep -c '^sleep' "$T/log")" = 2 ] || bad "supervise didn't wait between runs"
grep -q '^sleep 2$' "$T/log" || bad "supervise didn't back off"
grep -q 'prog exited (7)' "$T/log" || bad "exit not logged"
PATH="$T/bin:$PATH" sh "$here/bin/archminimal-supervise" > /dev/null 2>&1; [ $? = 2 ] || bad "no program accepted"

if [ $fail = 0 ]; then echo "  ok   lock scripts"; else exit 1; fi
