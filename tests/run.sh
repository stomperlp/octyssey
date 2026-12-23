#!/bin/sh
# Runs every *_test scene side by side and says how each went. From anywhere:
#   tests/run.sh             all of them
#   tests/run.sh eel gates   just these
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)

# Is there a class or a picture Godot hasn't seen yet? Only then it has to look through the
# project first: that writes into .godot, where an open editor is working too.
is_new() {
	classes=.godot/global_script_class_cache.cfg
	[ -f "$classes" ] || return 0
	for script in $(grep -rl --include='*.gd' '^class_name ' . | sed 's|^\./||'); do
		grep -q "\"path\": \"res://$script\"" "$classes" || return 0
		grep -q "\"class\": &\"$(sed -n 's/^class_name \([A-Za-z0-9_]*\).*/\1/p' "$script")\"" "$classes" || return 0
	done
	for picture in $(find . -name '*.png' -not -path './.godot/*' -not -path './design/*'); do
		[ -f "$picture.import" ] || return 0
		[ -f "$(sed -n 's|^path="res://\(.*\)"|\1|p' "$picture.import")" ] || return 0
	done
	return 1
}
if is_new; then
	godot --headless --import --path . > "$out/import" 2>&1
	if grep -q "SCRIPT ERROR" "$out/import"; then grep -A1 "SCRIPT ERROR" "$out/import"; exit 1; fi
fi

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
