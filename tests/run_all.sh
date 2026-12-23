#!/bin/sh
# Runs the primary Luanti verification suite (pure-Lua unit tests, then the headless
# in-server self-test). Pass --with-web (or set CM_WITH_WEB=1) to also run the
# experimental web companion checks (experimental/web/).
#
# Usage: tests/run_all.sh [--with-web] [path-to-luanti-binary]
set -e
cd "$(dirname "$0")/.."

WITH_WEB="${CM_WITH_WEB:-0}"
SERVER_ARG=""
for arg in "$@"; do
	if [ "$arg" = "--with-web" ]; then
		WITH_WEB=1
	elif [ -z "$SERVER_ARG" ]; then
		SERVER_ARG="$arg"
	fi
done

LUA="$(command -v luajit || command -v lua5.1 || true)"
if [ -n "$LUA" ]; then
	for t in tests/test_*.lua; do "$LUA" "$t"; done
else
	echo "Skipping unit tests: install luajit (macOS: brew install luajit) to run them."
fi

if command -v python3 >/dev/null 2>&1 && [ -f tests/test_ai_bridge.py ]; then
	echo "=== Python unit tests (tests/test_ai_bridge.py) ==="
	python3 -m unittest tests/test_ai_bridge.py
fi

if [ -n "$SERVER_ARG" ]; then
	tests/run_server_test.sh "$SERVER_ARG"
else
	tests/run_server_test.sh
fi

if [ "$WITH_WEB" = "1" ]; then
	if [ -d experimental/web ]; then
		WEB_DIR="experimental/web"
	else
		WEB_DIR="web"
	fi
	echo "=== Experimental web companion ($WEB_DIR/) ==="
	if command -v php >/dev/null 2>&1 && [ -d "$WEB_DIR/api" ]; then
		for f in "$WEB_DIR"/api/*.php; do
			[ -f "$f" ] && php -l "$f"
		done
	fi
	if command -v node >/dev/null 2>&1; then
		if [ -n "$LUA" ]; then
			node tests/test_web.mjs --require-lua
		else
			node tests/test_web.mjs
		fi
	else
		echo "Skipping experimental web tests: Node.js is not installed."
	fi
else
	echo "Note: pass --with-web to also test the experimental web companion."
fi
