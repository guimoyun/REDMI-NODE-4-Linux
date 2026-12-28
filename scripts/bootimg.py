#!/usr/bin/env python3
"""Android boot.img (v0/v1/v2) inspector and lossless rebuilder.

Used by build-standalone.sh to produce TWRP-flashable boot.img files without changing
the verified kernel gzip stream, initramfs, or appended stock DTB unless
explicitly requested.

Usage:
  bootimg.py info    <boot.img>
  bootimg.py extract <boot.img> <outdir>
  bootimg.py rebuild <in.img> <out.img> [--cmdline STR]
                     [--kernel FILE] [--ramdisk FILE] [--dtb FILE]
"""

import argparse
import hashlib
import json
import os
import struct
import sys
import zlib

HEADER_FIELDS = (
    "kernel_size", "kernel_addr", "ramdisk_size", "ramdisk_addr",
    "second_size", "second_addr", "tags_addr", "page_size",
    "header_version", "os_version",
)
CMDLINE_OFFSET = 64
CMDLINE_SIZE = 512
MAX_LK_CMDLINE = 99  # stock LK passes only the first 99 chars


def align(x, page):
    return (x + page - 1) // page * page


def sha(data):
    return hashlib.sha256(data).hexdigest()


def parse(path):
    d = open(path, "rb").read()
    if d[:8] != b"ANDROID!":
        raise ValueError("not an Android boot image (bad magic)")
    vals = dict(zip(HEADER_FIELDS, struct.unpack("<10I", d[8:48])))
    ps = vals["page_size"]
    if ps == 0 or len(d) < ps:
        raise ValueError("invalid page_size")
    ko = ps
    ro = ko + align(vals["kernel_size"], ps)
    so = ro + align(vals["ramdisk_size"], ps)
    tail_off = so + align(vals["second_size"], ps)
    kernel = d[ko:ko + vals["kernel_size"]]
    ramdisk = d[ro:ro + vals["ramdisk_size"]]
    second = d[so:so + vals["second_size"]]
    tail = d[tail_off:]
    cmdline = d[CMDLINE_OFFSET:CMDLINE_OFFSET + CMDLINE_SIZE].rstrip(b"\0").decode("utf-8", "replace")
    header = bytearray(d[:ps])
    return {
        "raw": d, "header": header, "vals": vals, "cmdline": cmdline,
        "kernel": kernel, "ramdisk": ramdisk, "second": second, "tail": tail,
    }


def split_gz_dtb(blob):
    """Split a gzip kernel from an optionally appended DTB."""
    if blob[:2] != b"\x1f\x8b":
        return blob, b""
    dec = zlib.decompressobj(16 + zlib.MAX_WBITS)
    try:
        dec.decompress(blob, 64 * 1024 * 1024)
    except zlib.error:
        return blob, b""
    return blob[:len(blob) - len(dec.unused_data)], dec.unused_data


def rebuild(img, cmdline=None, kernel=None, ramdisk=None, dtb=None):
    vals = img["vals"]
    hdr = bytearray(img["header"])
    ps = vals["page_size"]

    if cmdline is not None:
        cb = cmdline.encode("utf-8")
        if len(cb) > CMDLINE_SIZE - 1:
            raise ValueError("cmdline too long for boot header")
        if len(cb) > MAX_LK_CMDLINE:
            print(f"WARNING: cmdline is {len(cb)} chars; stock LK only passes {MAX_LK_CMDLINE}",
                  file=sys.stderr)
        hdr[CMDLINE_OFFSET:CMDLINE_OFFSET + CMDLINE_SIZE] = cb.ljust(CMDLINE_SIZE, b"\0")

    k_raw = kernel if kernel is not None else img["kernel"]
    r_raw = ramdisk if ramdisk is not None else img["ramdisk"]
    _, orig_dtb = split_gz_dtb(img["kernel"])
    k_gz, embedded_dtb = split_gz_dtb(k_raw)
    use_dtb = dtb if dtb is not None else (embedded_dtb or orig_dtb)
    k_blob = k_gz + use_dtb

    struct.pack_into("<I", hdr, 8, len(k_blob))
    struct.pack_into("<I", hdr, 16, len(r_raw))

    out = bytearray(hdr)
    out += k_blob + b"\0" * (align(len(k_blob), ps) - len(k_blob))
    out += r_raw + b"\0" * (align(len(r_raw), ps) - len(r_raw))
    out += img["second"] + b"\0" * (align(len(img["second"]), ps) - len(img["second"]))
    out += img["tail"]
    return bytes(out)


def create(header_json, kernel_gz, ramdisk_gz, output, cmdline=None, dtb=b""):
    """Build an Android v0 boot.img from saved header parameters (no base ZIP)."""
    h = json.load(open(header_json))
    ps = int(h["page_size"])
    hdr = bytearray(ps)
    hdr[:8] = b"ANDROID!"
    k_blob = kernel_gz + dtb
    r_blob = ramdisk_gz
    fields = [
        len(k_blob), int(h["kernel_addr"]),
        len(r_blob), int(h["ramdisk_addr"]),
        0, int(h["second_addr"]),
        int(h["tags_addr"]), ps,
        int(h["header_version"]), int(h["os_version"]),
    ]
    struct.pack_into("<10I", hdr, 8, *fields)
    hdr[48:64] = h.get("name", "").encode("utf-8")[:16].ljust(16, b"\0")
    cb = (cmdline if cmdline is not None else h.get("cmdline", "")).encode("utf-8")
    if len(cb) > CMDLINE_SIZE - 1:
        raise ValueError("cmdline too long for boot header")
    if len(cb) > MAX_LK_CMDLINE:
        print(f"WARNING: cmdline is {len(cb)} chars; stock LK only passes {MAX_LK_CMDLINE}",
              file=sys.stderr)
    hdr[CMDLINE_OFFSET:CMDLINE_OFFSET + CMDLINE_SIZE] = cb.ljust(CMDLINE_SIZE, b"\0")
    hdr[576:608] = bytes.fromhex(h.get("id", "00" * 32))
    hdr[608:1632] = h.get("extra_cmdline", "").encode("utf-8")[:1023].ljust(1024, b"\0")

    out = bytearray(hdr)
    out += k_blob + b"\0" * (align(len(k_blob), ps) - len(k_blob))
    out += r_blob + b"\0" * (align(len(r_blob), ps) - len(r_blob))
    return bytes(out)


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p_info = sub.add_parser("info")
    p_info.add_argument("image")
    p_ext = sub.add_parser("extract")
    p_ext.add_argument("image")
    p_ext.add_argument("outdir")
    p_reb = sub.add_parser("rebuild")
    p_reb.add_argument("image")
    p_reb.add_argument("output")
    p_reb.add_argument("--cmdline")
    p_reb.add_argument("--kernel")
    p_reb.add_argument("--ramdisk")
    p_reb.add_argument("--dtb")
    p_create = sub.add_parser("create")
    p_create.add_argument("header")
    p_create.add_argument("kernel_gz")
    p_create.add_argument("ramdisk_gz")
    p_create.add_argument("output")
    p_create.add_argument("--cmdline")
    p_create.add_argument("--dtb")
    a = ap.parse_args()

    if a.cmd == "create":
        data = create(
            a.header,
            open(a.kernel_gz, "rb").read(),
            open(a.ramdisk_gz, "rb").read(),
            a.output,
            cmdline=a.cmdline,
            dtb=open(a.dtb, "rb").read() if a.dtb else b"",
        )
        open(a.output, "wb").write(data)
        print(f"wrote {a.output} ({len(data)} bytes, sha256 {sha(data)})")
        return

    img = parse(a.image)
    if a.cmd == "info":
        print("sha256    :", sha(img["raw"]))
        for k, v in img["vals"].items():
            print(f"{k:15}: {v}")
        print(f"{'cmdline':15}: {img['cmdline']}")
        kgz, dtb = split_gz_dtb(img["kernel"])
        print(f"{'kernel_gz':15}: {len(kgz)} bytes")
        print(f"{'appended_dtb':15}: {len(dtb)} bytes")
        print(f"{'ramdisk':15}: {len(img['ramdisk'])} bytes")
        print(f"{'tail':15}: {len(img['tail'])} bytes")
        print(f"{'total':15}: {len(img['raw'])} bytes")
    elif a.cmd == "extract":
        os.makedirs(a.outdir, exist_ok=True)
        kgz, dtb = split_gz_dtb(img["kernel"])
        open(os.path.join(a.outdir, "kernel.gz"), "wb").write(kgz)
        open(os.path.join(a.outdir, "ramdisk.gz"), "wb").write(img["ramdisk"])
        if dtb:
            open(os.path.join(a.outdir, "stock.dtb"), "wb").write(dtb)
        if img["tail"]:
            open(os.path.join(a.outdir, "tail.bin"), "wb").write(img["tail"])
        open(os.path.join(a.outdir, "cmdline.txt"), "w").write(img["cmdline"] + "\n")
        print(f"extracted to {a.outdir}")
    elif a.cmd == "rebuild":
        data = rebuild(
            img,
            cmdline=a.cmdline,
            kernel=open(a.kernel, "rb").read() if a.kernel else None,
            ramdisk=open(a.ramdisk, "rb").read() if a.ramdisk else None,
            dtb=open(a.dtb, "rb").read() if a.dtb else None,
        )
        open(a.output, "wb").write(data)
        print(f"wrote {a.output} ({len(data)} bytes, sha256 {sha(data)})")


if __name__ == "__main__":
    main()
