#!/bin/sh
# Writes experimental/web/data/museum.json: the museum exactly as crystalminer builds it, recorded by tools/cmdump in a fresh world on a headless Luanti server. Run from anywhere; needs Luanti.
#
# Usage: tools/export_museum.sh [path-to-luanti-binary]
# Without an argument it looks for luantiserver, minetestserver, luanti or minetest on the PATH.
#
# The game is copied under its own game id (cmexport), because a Luanti installed with a games/crystalminer of its own (for example a link to a working copy) would otherwise load that instead.
set -e
cd "$(dirname "$0")/.."
REPO="$(pwd)"

SERVER="$1"
if [ -z "$SERVER" ]; then
	for b in luantiserver minetestserver luanti minetest; do
		if command -v "$b" >/dev/null 2>&1; then SERVER="$(command -v "$b")"; break; fi
	done
fi
if [ -z "$SERVER" ]; then
	for app in /Applications/luanti.app /Applications/Luanti.app /Applications/minetest.app; do
		if [ -d "$app/Contents/MacOS" ]; then
			for f in "$app"/Contents/MacOS/*; do
				if [ -f "$f" ] && [ -x "$f" ]; then SERVER="$f"; break 2; fi
			done
		fi
	done
fi
if [ -z "$SERVER" ]; then echo "No Luanti binary found. Pass its path: tools/export_museum.sh /path/to/luanti"; exit 1; fi
case "$(basename "$SERVER")" in
	*server*) MODE="" ;;
	*) MODE="--server" ;;
esac

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/games/cmexport" "$TMP/world/worldmods" "$TMP/home/Library/Application Support/minetest" "$TMP/home/Library/Application Support/luanti"
# A copy, not a link: Git Bash on Windows cannot make links, and the server must not see later edits.
for item in game.conf settingtypes.txt mods menu; do cp -r "$REPO/$item" "$TMP/games/cmexport/"; done
cp -r "$REPO/tools/cmdump" "$TMP/world/worldmods/cmdump"
printf 'gameid = cmexport\nbackend = sqlite3\nplayer_backend = sqlite3\nauth_backend = sqlite3\nmod_storage_backend = sqlite3\n' > "$TMP/world/world.mt"
# One emerge thread: nothing else asks for map blocks while the museum is built, so none is written over it.
printf 'server_announce = false\nnum_emerge_threads = 1\ncrystalminer.pretest = false\n' > "$TMP/minetest.conf"

TIMEOUT=""
command -v timeout >/dev/null 2>&1 && TIMEOUT="timeout 300"
HOME="$TMP/home" LUANTI_GAME_PATH="$TMP/games" MINETEST_GAME_PATH="$TMP/games" $TIMEOUT "$SERVER" $MODE \
	--world "$TMP/world" --config "$TMP/minetest.conf" --port 30188 > "$TMP/server.log" 2>&1 || true

if [ ! -f "$TMP/world/museum.json" ]; then
	echo "The museum was not recorded. Server log:"
	grep -v "SHA256" "$TMP/server.log" | tail -30
	exit 1
fi
grep "\[cmdump\]" "$TMP/server.log" | sed 's/.*\[cmdump\] /museum: /'
WEB=experimental/web
mkdir -p "$WEB/data"
cp "$TMP/world/museum.json" "$WEB/data/museum.json"
echo "$WEB/data/museum.json: $(wc -c < "$WEB/data/museum.json") bytes"

# The museum's textures under their game names in experimental/web/textures/game/: those referenced by the recorded museum (blocks, pictures, NPCs, static signs) plus the dynamic panel/plaque bases, bars, and glyph sets (see experimental/web/js/signs.js and sign_layout.js).
OUTT="$WEB/textures/game"
rm -rf "$OUTT"
mkdir -p "$OUTT"
SRC=mods/crystalminer/textures
{
	cat "$TMP/world/museum_textures.txt"
	grep -oE 'crystalminer_[A-Za-z0-9_-]+\.png' "$WEB/data/museum.json" || true
	printf '%s\n' crystalminer_sign_back.png crystalminer_sign_rule.png \
		crystalminer_sign_bar_1.png crystalminer_sign_bar_2.png \
		crystalminer_sign_bar_3.png crystalminer_sign_bar_4.png \
		crystalminer_sign_hbar_1.png crystalminer_sign_hbar_2.png \
		crystalminer_sign_hbar_3.png crystalminer_sign_hbar_4.png
	for f in "$SRC"/crystalminer_sign_panel_*.png "$SRC"/crystalminer_sign_plaque_*.png \
		"$SRC"/crystalminer_b26_*.png "$SRC"/crystalminer_b17_*.png \
		"$SRC"/crystalminer_r20_*.png "$SRC"/crystalminer_r18_*.png \
		"$SRC"/crystalminer_r16_*.png; do
		[ -f "$f" ] && basename "$f"
	done
} | sort -u > "$TMP/needed_textures.txt"
n=0
while read -r name; do
	if [ -n "$name" ] && [ -f "$SRC/$name" ]; then cp "$SRC/$name" "$OUTT/"; n=$((n + 1)); fi
done < "$TMP/needed_textures.txt"
echo "$OUTT: $n textures"
