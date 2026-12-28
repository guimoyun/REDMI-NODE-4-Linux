#!/bin/sh
# Compare the public kernel's nikel DTB with the reference DTB in assets/.
#
#   ./scripts/check_dtb_delta.sh [embedded-nikel.dtb]
#
# Prints the number of differing properties and lists them. The 17 runtime
# overrides are documented in patches/dtb-delta.md.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/common.sh"
. "$ROOT/config.sh"

EMBEDDED="${1:-$ROOT/assets/embedded-nikel.dtb}"
SRC="${KERNEL_SRC:-$ROOT/sources/linux-nikel}"
DTBOUT="${KERNEL_DTB_OUT:-$ROOT/build/dtb-out}"
need make python3

[ -f "$EMBEDDED" ] || die "reference DTB not found: $EMBEDDED"
[ -d "$SRC/.git" ] || die "kernel source not found: $SRC (run ./scripts/sync-kernel.sh first)"

if [ ! -f "$DTBOUT/.config" ]; then
	say "no .config in $DTBOUT; running defconfig"
	make -s -C "$SRC" O="$DTBOUT" ARCH=arm64 defconfig >/dev/null
fi
say "compiling mainline nikel DTB"
make -s -C "$SRC" O="$DTBOUT" ARCH=arm64 dtbs >/dev/null
SOURCE_DTB="$DTBOUT/arch/arm64/boot/dts/mediatek/mt6797-xiaomi-nikel.dtb"
[ -f "$SOURCE_DTB" ] || die "mt6797-xiaomi-nikel.dtb not produced"

python3 - "$SOURCE_DTB" "$EMBEDDED" <<'PY'
import struct, sys

def parse(path):
    d = open(path, 'rb').read()
    (magic, total, off_s, off_st, off_r, ver, lc, bcpu, sz_st, sz_s) = \
        struct.unpack('>10I', d[:40])
    assert magic == 0xd00dfeed, 'not a DTB: ' + path
    strings = d[off_st:off_st + sz_st]
    s = d[off_s:off_s + sz_s]
    def cstr(b, off):
        e = b.find(b'\0', off)
        return b[off:e].decode('utf-8', 'replace')
    pos = 0
    path_stack = []
    props = {}
    while pos < len(s):
        tok, = struct.unpack('>I', s[pos:pos+4]); pos += 4
        if tok == 1:
            name = cstr(s, pos)
            pos = (pos + len(name) + 1 + 3) // 4 * 4
            path_stack.append(name or '/')
        elif tok == 2:
            if path_stack: path_stack.pop()
        elif tok == 3:
            plen, noff = struct.unpack('>II', s[pos:pos+8]); pos += 8
            pname = cstr(strings, noff)
            val = s[pos:pos+plen]
            pos = (pos + plen + 3) // 4 * 4
            props[('/'.join(x for x in path_stack if x), pname)] = val
        elif tok == 9:
            break
        else:
            break
    return props

def fmt(v):
    if v is None: return '<MISSING>'
    try:
        t = v.rstrip(b'\0').decode('utf-8')
        if all(32 <= ord(c) < 127 or c in '\t\n\r' for c in t):
            return repr(t[:120])
    except UnicodeDecodeError:
        pass
    return v[:48].hex()

a = parse(sys.argv[1])
b = parse(sys.argv[2])
diff = sorted(set(a) | set(b), key=lambda k: (k[0], k[1]))
diff = [k for k in diff if a.get(k) != b.get(k)]
print('source props: %d   reference props: %d   differences: %d' %
      (len(a), len(b), len(diff)))
for p, n in diff:
    print('  %-58s %-24s src=%s' % (p, n, fmt(a.get((p, n)))))
    print('  %-58s %-24s ref=%s' % ('', '', fmt(b.get((p, n)))))
PY
