#!/bin/sh
# Upload TWRP flashable ZIPs to a GitHub Release.
# GitHub rejects files >100 MiB in the git tree, so flashable packages live
# as Release assets (limit 2 GiB per asset) instead of being committed.
#
#   GITHUB_TOKEN=ghp_xxx ./scripts/publish_release.sh guimoyun REDMI-NODE-4-Linux v1.0 \
#       /path/to/nikel-linux-standalone-full-TWRP.zip \
#       /path/to/nikel-linux-standalone-bootfix-TWRP.zip
#
# Optional RELEASE_NAME / RELEASE_BODY customize the release metadata.
# Re-running the same command replaces existing assets with the same name.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/common.sh"

OWNER=${1:-}
REPO=${2:-}
TAG=${3:-}
[ -n "$OWNER" ] && [ -n "$REPO" ] && [ -n "$TAG" ] || \
	die "usage: $0 <owner> <repo> <tag> <zip> [zip...]"
shift 3
[ "$#" -gt 0 ] || die "usage: $0 <owner> <repo> <tag> <zip> [zip...]"
[ -n "$GITHUB_TOKEN" ] || die "GITHUB_TOKEN is required"

API="https://api.github.com/repos/$OWNER/$REPO"
HEADER="Authorization: Bearer $GITHUB_TOKEN"

NAME="${RELEASE_NAME:-nikel-linux $TAG - TWRP packages}"
BODY="${RELEASE_BODY:-Standalone TWRP flashable packages for Redmi Note 4 MTK (nikel): self-compiled mainline Linux 7.4-rc5 + Debian 13. See README for installation and known issues.}"

# Create the release if the tag does not exist yet.
REL=$(curl -fsS -H "$HEADER" "$API/releases/tags/$TAG" 2>/dev/null || true)
if [ -z "$REL" ]; then
	say "creating release $TAG"
	PAYLOAD=$(python3 -c '
import json, sys
print(json.dumps({"tag_name": sys.argv[1], "name": sys.argv[2], "body": sys.argv[3]}))
' "$TAG" "$NAME" "$BODY")
	REL=$(curl -fsS -X POST -H "$HEADER" -H "Accept: application/vnd.github+json" \
		-d "$PAYLOAD" "$API/releases")
fi

UPLOAD=$(printf '%s' "$REL" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("upload_url",""))')
[ -n "$UPLOAD" ] || die "could not parse upload_url from release $TAG"
URL="${UPLOAD%%\{*}"

for ZIP in "$@"; do
	[ -f "$ZIP" ] || die "zip not found: $ZIP"
	ASSET=$(basename "$ZIP")
	SIZE=$(du -h "$ZIP" | cut -f1)

	# Delete an existing asset of the same name so the upload is idempotent.
	EXISTING=$(printf '%s' "$REL" | python3 -c '
import sys, json
name = sys.argv[1]
try:
    assets = json.load(sys.stdin).get("assets", [])
except Exception:
    assets = []
print("\n".join(str(a["id"]) for a in assets if a.get("name") == name))
' "$ASSET")
	for ID in $EXISTING; do
		say "deleting old asset $ASSET (id $ID)"
		curl -fsS -X DELETE -H "$HEADER" "$API/releases/assets/$ID" >/dev/null
	done

	say "uploading $ASSET ($SIZE)"
	code=$(curl -sS -o /tmp/nikel-release-upload.json -w '%{http_code}' \
		-X POST -H "$HEADER" -H "Content-Type: application/zip" \
		--data-binary "@$ZIP" "${URL}?name=$ASSET")
	case "$code" in
		201) say "ok: $ASSET" ;;
		*)   die "upload failed (HTTP $code): $(head -c 400 /tmp/nikel-release-upload.json)" ;;
	esac
done

say "release page: https://github.com/$OWNER/$REPO/releases/tag/$TAG"
