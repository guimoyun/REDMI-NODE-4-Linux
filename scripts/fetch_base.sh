#!/bin/sh
# Locate or fetch the verified v2 base TWRP package.
# Result (absolute path only) is printed to stdout; all messages go to stderr.
set -e
. "$(dirname "$0")/common.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/config.sh"

abspath() {
	case "$1" in
		/*) printf '%s\n' "$1" ;;
		*)  (cd "$(dirname "$1")" && printf '%s/%s\n' "$(pwd)" "$(basename "$1")") ;;
	esac
}

if [ -n "$BASE_ZIP" ]; then
	[ -f "$BASE_ZIP" ] || die "BASE_ZIP not found: $BASE_ZIP"
	verify_sha "$BASE_ZIP" "$BASE_SHA256"
	abspath "$BASE_ZIP"
	exit 0
fi

# Auto-discover a local copy (not committed to git due to GitHub file limits)
for cand in \
	"$ROOT/payload/nikel-linux-v2-TWRP.zip" \
	"$ROOT/payload/nikel-linux-v2-full-TWRP.zip" \
	/workspace/nikel-linux-v2-full-TWRP.zip
do
	if [ -f "$cand" ]; then
		warn "using local base: $cand"
		abspath "$cand"
		exit 0
	fi
done

if [ -n "$BASE_URL" ] || { [ -n "${BASE_RELEASE:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ]; }; then
	mkdir -p "$ROOT/payload"
	out="$ROOT/payload/nikel-linux-v2-TWRP.zip"
	if [ -n "$BASE_URL" ]; then
		url=$BASE_URL
	else
		url="https://github.com/${GITHUB_REPOSITORY}/releases/download/${BASE_RELEASE}/nikel-linux-v2-TWRP.zip"
	fi
	warn "downloading base from $url"
	if command -v curl >/dev/null 2>&1; then
		curl -fL --retry 3 -o "$out" "$url"
	else
		wget -O "$out" "$url"
	fi
	verify_sha "$out" "${BASE_SHA256:-$V2_ZIP_SHA256}"
	abspath "$out"
	exit 0
fi

die "no base package found. Put nikel-linux-v2-TWRP.zip in payload/ or set BASE_URL / BASE_ZIP."
