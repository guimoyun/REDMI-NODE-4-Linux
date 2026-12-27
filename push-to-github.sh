#!/bin/sh
# Create the GitHub repository and push this builder.
# Requires GITHUB_TOKEN (with repo scope), or GitHub OAuth authorization.
#
#   GITHUB_TOKEN=ghp_xxx ./push-to-github.sh <owner>
#   ./push-to-github.sh <owner>            # if GITHUB_TOKEN already in env
set -e
. "$(dirname "$0")/scripts/common.sh"
ROOT="$(cd "$(dirname "$0")" && pwd)"
OWNER=${1:-}
REPO=${REPO:-nikel-linux-builder}

[ -n "$OWNER" ] || die "usage: $0 <github-owner>"
[ -n "$GITHUB_TOKEN" ] || die "GITHUB_TOKEN is required"

need git curl

say "creating $OWNER/$REPO if absent"
PRIVATE="${PRIVATE:-false}"
code=$(curl -s -o /dev/null -w '%{http_code}' \
	-H "Authorization: Bearer $GITHUB_TOKEN" \
	-X POST https://api.github.com/user/repos \
	-d "{\"name\":\"$REPO\",\"description\":\"One-command TWRP package builder for Xiaomi Redmi Note 4 MTK (nikel) mainline Linux + Debian 13\",\"private\":$PRIVATE}")
case "$code" in
	201) say "repository created" ;;
	422) say "repository already exists, continuing" ;;
	*)   die "GitHub API returned HTTP $code" ;;
esac

cd "$ROOT"
if [ ! -d .git ]; then
	git init -b main
	git config user.name "${GIT_USER:-nikel-builder}"
	git config user.email "${GIT_EMAIL:-nikel-builder@users.noreply.github.com}"
fi
git add -A
git commit -m "Initial nikel TWRP builder" 2>/dev/null || true
git remote remove origin 2>/dev/null || true
git push "https://oauth2:${GITHUB_TOKEN}@github.com/${OWNER}/${REPO}.git" main
git remote add origin "https://github.com/${OWNER}/${REPO}.git"
say "pushed to https://github.com/$OWNER/$REPO"
