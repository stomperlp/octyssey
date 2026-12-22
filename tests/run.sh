#!/bin/sh
# Runs every *_test scene side by side and says how each went. From anywhere:
#   tests/run.sh             all of them
#   tests/run.sh eel gates   just these
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
godot --headless --import --path . > "$out/import" 2>&1
if grep -q "SCRIPT ERROR" "$out/import"; then grep -A1 "SCRIPT ERROR" "$out/import"; exit 1; fi
[ $# -gt 0 ] || set -- $(cd tests && ls *_test.tscn | sed 's/_test.tscn//')
for name in "$@"; do
	XDG_DATA_HOME="$out/data_$name" timeout 120 godot --headless --fixed-fps 60 --quit-after 100000 --path . "res://tests/${name}_test.tscn" > "$out/$name" 2>&1 &
done
wait
failed=0  # (each has its own user:// folder, so they stay away from yours)
for name in "$@"; do
	echo "$name: $(grep -c '^  ok' "$out/$name") ok, $(tail -n 1 "$out/$name")"
	grep -E -A2 'FAIL  |ERROR|WARNING' "$out/$name" | head -n 40
	grep -q '^PASS' "$out/$name" && ! grep -q 'ERROR' "$out/$name" || failed=1
done
rm -r "$out"
exit $failed
