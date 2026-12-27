#!/bin/sh
# Host the 434 MiB v2 base package as a GitHub Release asset.
# GitHub blocks >100 MiB files in the git tree but allows up to 2 GiB per
# Release asset. Once uploaded, ./build.sh auto-downloads it via BASE_RELEASE.
#
#   GITHUB_TOKEN=ghp_xxx ./scripts/upload_release.sh <owner> [path-to-zip]
#   TAG=v2 REPO=nikel-linux-builder ./scripts/upload_release.sh <owner>
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/common.sh"
. "$ROOT/config.sh"

OWNER=${1:-}
REPO=${REPO:-nikel-linux-builder}
TAG=${BASE_RELEASE:-v2}
ZIP=${2:-${BASE_ZIP:-$ROOT/payload/nikel-linux-v2-TWRP.zip}}
ASSET="nikel-linux-v2-TWRP.zip"
need curl

[ -n "$OWNER" ] || die "usage: $0 <github-owner> [path-to-zip]"
[ -n "$GITHUB_TOKEN" ] || die "GITHUB_TOKEN is required"
[ -f "$ZIP" ] || die "base zip not found: $ZIP"

API="https://api.github.com/repos/$OWNER/$REPO"
UPLOAD=$(curl -fsS -H "Authorization: Bearer $GITHUB_TOKEN" \
	"$API/releases/tags/$TAG" 2>/dev/null | \
	python3 -c 'import sys,json; print(json.load(sys.stdin).get("upload_url",""))' 2>/dev/null || true)

if [ -z "$UPLOAD" ]; then
	say "creating release $TAG"
	UPLOAD=$(curl -fsS -X POST -H "Authorization: Bearer $GITHUB_TOKEN" \
		-d "{\"tag_name\":\"$TAG\",\"name\":\"v2 base package\",\"body\":\"Verified nikel-linux-v2 base package for nikel-linux-builder.\"}" \
		"$API/releases" | \
		python3 -c 'import sys,json; print(json.load(sys.stdin)["upload_url"])')
fi

URL="${UPLOAD%%\{*}"
say "uploading $ZIP ($(du -h "$ZIP" | cut -f1)) as $ASSET"
code=$(curl -sS -o /tmp/nikel-release-upload.json -w '%{http_code}' \
	-X POST -H "Authorization: Bearer $GITHUB_TOKEN" \
	-H "Content-Type: application/zip" \
	--data-binary "@$ZIP" \
	"${URL}?name=$ASSET")
case "$code" in
	201) say "uploaded: https://github.com/$OWNER/$REPO/releases/tag/$TAG" ;;
	422) die "asset already exists; delete it from the release first: $URL" ;;
	*)   die "upload failed (HTTP $code): $(head -c 300 /tmp/nikel-release-upload.json)" ;;
esac
