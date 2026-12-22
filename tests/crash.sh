#!/bin/bash
# Kills the running game at all sorts of moments, starts it again, and checks that the
# save is still good and is the last one made. Each run has a user:// folder of its own,
# so yours is safe. Takes about a minute:   tests/crash.sh [runs per event]
cd "$(dirname "$0")/.." || exit 1
runs=${1:-6}
out=$(mktemp -d)
export CRASH_TEST=1
one() {
	export XDG_DATA_HOME="$2/$1_$3"
	mkdir -p "$XDG_DATA_HOME"
	for step in play check; do
		timeout 40 godot --headless --fixed-fps 60 --path . res://tests/crash_driver.tscn -- $step "$1" "$3" > "$XDG_DATA_HOME/$step.txt" 2>&1
	done
	grep -h RESULT "$XDG_DATA_HOME/check.txt" || echo "RESULT FAIL $1: no answer ($3)"
	grep -h -A1 "SCRIPT ERROR" "$XDG_DATA_HOME"/*.txt
	rm -r "$XDG_DATA_HOME"
}
export -f one
for event in saving settings right_after travelling boss dying menu dialog window_closed quit_to_title asked_to_stop crash; do
	n=$runs
	[ $event = saving ] && n=$((runs * 6))  # the one that matters most
	for i in $(seq "$n"); do echo "$event $i"; done
done | xargs -P 6 -L 1 bash -c 'one "$0" "'"$out"'" "$1" 2> /dev/null' > "$out/results"
for event in $(cut -d' ' -f3 "$out/results" | tr -d : | sort -u); do
	echo "$event $(grep -c "RESULT ok $event" "$out/results") ok, $(grep -c "RESULT FAIL $event" "$out/results") failed, $(grep -c "ok $event.*halfway" "$out/results") of them halfway through writing"
done
grep -v "RESULT ok" "$out/results"
bad=$(grep -vc "RESULT ok" "$out/results")
rm -r "$out"
[ "$bad" = 0 ]
