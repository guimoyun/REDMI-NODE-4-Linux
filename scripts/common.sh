#!/bin/sh
# Shared helpers for nikel-linux-builder

say()   { printf '%s\n' "$*"; }
warn()  { printf 'WARN: %s\n' "$*" >&2; }
die()   { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

need() {
	for c in "$@"; do
		command -v "$c" >/dev/null 2>&1 || die "required tool not found: $c"
	done
}

sha256() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$1" | awk '{print $1}'
	else
		shasum -a 256 "$1" | awk '{print $1}'
	fi
}

verify_sha() {
	[ -z "$2" ] && return 0
	got=$(sha256 "$1")
	[ "$got" = "$2" ] || die "SHA256 mismatch for $1: expected $2, got $got"
}
