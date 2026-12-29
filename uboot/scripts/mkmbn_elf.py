#!/usr/bin/env python3
"""
Qualcomm MBN v6 unsigned hash-segment wrapper for IPQ6018 0:APPSBL ELF images.

Matches the exact stock Linksys MR7500 0_APPSBL_uboot.bin MBN v6 format:
  - 48-byte MBN v6 header at hash segment offset:
      image_id    = 21 (0x15, APPSBL)
      version     = 6
      qti_md_sz   = 0
      oem_md_sz   = 0
      hash_tbl_sz = num_ph * 48 (SHA-384 per program header)
      code_sz     = num_ph * 48
      qti_sig_sz  = 0, qti_cert_sz = 0
      oem_sig_sz  = 0, oem_cert_sz = 0
  - Followed by num_ph * 48 bytes:
      - PH[0] (ELF header + program headers): SHA-384
      - Hash segment PH (p_flags & 0x07000000 == 0x02000000): 48 zero bytes
      - Empty PHs (p_filesz == 0): 48 zero bytes
      - All other PHs: SHA-384(segment bytes)

Supports both ELF32 (EM_ARM) and ELF64 (EM_AARCH64), and includes --verify-stock
to prove 100% byte-for-byte parity with an existing stock 0_APPSBL_uboot.bin.
"""
import argparse
import hashlib
import pathlib
import struct
import sys

MI_PBT_SEGMENT_TYPE_MASK = 0x07000000
MI_PBT_HASH_SEGMENT = 0x02000000
MI_PBT_PHDR_SEGMENT = 0x07000000


def parse_elf_phdrs(data: bytes):
    if data[:4] != b"\x7fELF":
        raise ValueError("Input is not an ELF binary")
    ei_class = data[4]
    if ei_class == 1:
        e_phoff, = struct.unpack_from("<I", data, 28)
        e_phentsize, e_phnum = struct.unpack_from("<HH", data, 42)
        phs = []
        for i in range(e_phnum):
            p_type, p_off, p_va, p_pa, p_fsz, p_msz, p_flg, p_aln = struct.unpack_from(
                "<IIIIIIII", data, e_phoff + i * e_phentsize
            )
            phs.append((p_type, p_off, p_va, p_pa, p_fsz, p_msz, p_flg, p_aln))
        return ei_class, e_phoff, e_phentsize, phs
    elif ei_class == 2:
        e_phoff, = struct.unpack_from("<Q", data, 32)
        e_phentsize, e_phnum = struct.unpack_from("<HH", data, 54)
        phs = []
        for i in range(e_phnum):
            p_type, p_flg, p_off, p_va, p_pa, p_fsz, p_msz, p_aln = struct.unpack_from(
                "<IIQQQQQQ", data, e_phoff + i * e_phentsize
            )
            phs.append((p_type, p_off, p_va, p_pa, p_fsz, p_msz, p_flg, p_aln))
        return ei_class, e_phoff, e_phentsize, phs
    else:
        raise ValueError(f"Unsupported ELF class {ei_class}")


def build_hash_segment(data: bytes, phs, image_id: int = 21) -> bytes:
    hash_tbl_sz = len(phs) * 48
    hdr = struct.pack(
        "<12I",
        image_id,     # image_id (APPSBL = 21)
        6,            # MBN version 6
        0,            # qti_md_sz
        0,            # oem_md_sz
        hash_tbl_sz,  # hash_tbl_sz
        hash_tbl_sz,  # code_sz (matches stock 0_APPSBL_uboot.bin)
        0, 0,         # qti_sig_sz, qti_cert_sz
        0, 0,         # oem_sig_sz, oem_cert_sz
        0, 0,         # reserved
    )
    entries = []
    for p_type, p_off, _p_va, _p_pa, p_fsz, _p_msz, p_flg, _p_aln in phs:
        seg_type = p_flg & MI_PBT_SEGMENT_TYPE_MASK
        if seg_type == MI_PBT_HASH_SEGMENT or p_fsz == 0:
            entries.append(b"\x00" * 48)
        else:
            entries.append(hashlib.sha384(data[p_off:p_off + p_fsz]).digest())
    return hdr + b"".join(entries)


def wrap_elf_mbn_v6(in_bytes: bytes, hash_vaddr: int, image_id: int = 21) -> bytes:
    ei_class, e_phoff, e_phentsize, orig_phs = parse_elf_phdrs(in_bytes)
    align = 0x1000
    # Compute new PH list: PH[0]=phdr, PH[1]=hash segment, PH[2..]=input PT_LOAD/etc.
    new_phnum = 2 + len(orig_phs)
    ehdr_size = 52 if ei_class == 1 else 64
    phdr_filesz = ehdr_size + new_phnum * e_phentsize
    hash_off = align
    hash_filesz = 48 + new_phnum * 48
    hash_memsz = (hash_filesz + align - 1) & ~(align - 1)
    first_seg_off = ((hash_off + hash_memsz + 0x10000 - 1) & ~(0x10000 - 1))

    # Copy payload segments aligned cleanly
    out = bytearray(first_seg_off)
    new_phs = [
        (0, 0, 0, 0, phdr_filesz, 0, MI_PBT_PHDR_SEGMENT, 0),
        (0, hash_off, hash_vaddr, hash_vaddr, hash_filesz, hash_memsz, MI_PBT_HASH_SEGMENT | 0x00200000, align),
    ]
    cur = first_seg_off
    for p_type, p_off, p_va, p_pa, p_fsz, p_msz, p_flg, p_aln in orig_phs:
        if p_type == 1 and p_fsz > 0:  # PT_LOAD
            if cur % align:
                pad = align - (cur % align)
                out.extend(b"\x00" * pad)
                cur += pad
            seg_off = cur
            out.extend(in_bytes[p_off:p_off + p_fsz])
            cur += p_fsz
            new_phs.append((p_type, seg_off, p_va, p_pa, p_fsz, p_msz, p_flg, align))
        else:
            new_phs.append((p_type, 0, p_va, p_pa, 0, p_msz, p_flg, p_aln))

    # Write ELF header + updated program headers
    out[0:ehdr_size] = in_bytes[0:ehdr_size]
    if ei_class == 1:
        struct.pack_into("<I", out, 28, ehdr_size)
        struct.pack_into("<I", out, 32, 0)  # e_shoff = 0 (stripped)
        struct.pack_into("<H", out, 44, new_phnum)
        struct.pack_into("<HH", out, 48, 0, 0)  # e_shnum = 0, e_shstrndx = 0
        for i, ph in enumerate(new_phs):
            struct.pack_into("<IIIIIIII", out, ehdr_size + i * e_phentsize, *ph)
    else:
        struct.pack_into("<Q", out, 32, ehdr_size)
        struct.pack_into("<Q", out, 40, 0)  # e_shoff = 0 (stripped)
        struct.pack_into("<H", out, 56, new_phnum)
        struct.pack_into("<HH", out, 60, 0, 0)  # e_shnum = 0, e_shstrndx = 0
        for i, (pt, po, pva, ppa, pfs, pms, pfl, pal) in enumerate(new_phs):
            struct.pack_into("<IIQQQQQQ", out, ehdr_size + i * e_phentsize,
                             pt, pfl, po, pva, ppa, pfs, pms, pal)

    # Populate hash segment
    hseg = build_hash_segment(bytes(out), new_phs, image_id=image_id)
    out[hash_off:hash_off + len(hseg)] = hseg
    return bytes(out)


def self_test() -> int:
    # Synthetic ELF64 test to verify hash table round-trip
    ehdr = bytearray(64)
    ehdr[0:4] = b"\x7fELF"
    ehdr[4] = 2  # ELFCLASS64
    ehdr[5] = 1  # ELFDATA2LSB
    ehdr[6] = 1
    struct.pack_into("<HH", ehdr, 16, 2, 183)  # ET_EXEC, EM_AARCH64
    struct.pack_into("<Q", ehdr, 24, 0x4a400000)
    struct.pack_into("<Q", ehdr, 32, 64)
    struct.pack_into("<HHH", ehdr, 52, 64, 56, 1)
    ph = struct.pack("<IIQQQQQQ", 1, 7, 0x1000, 0x4a400000, 0x4a400000, 16, 16, 0x1000)
    raw = bytes(ehdr) + ph + b"\x00" * (0x1000 - 120) + b"\x1f\x20\x03\xd5" * 4
    wrapped = wrap_elf_mbn_v6(raw, hash_vaddr=0x4a500000)
    _, _, _, wphs = parse_elf_phdrs(wrapped)
    h_off, h_sz = wphs[1][1], wphs[1][4]
    rebuilt = build_hash_segment(wrapped, wphs)
    assert wrapped[h_off:h_off + h_sz] == rebuilt, "Round-trip hash mismatch!"
    print("[PASS] mkmbn_elf.py synthetic ELF64 round-trip self-test")
    return 0


def main():
    ap = argparse.ArgumentParser(description="Qualcomm MBN v6 unsigned hash-segment wrapper")
    ap.add_argument("--input", type=pathlib.Path, help="Input ELF (u-boot.elf)")
    ap.add_argument("--output", type=pathlib.Path, help="Output MBN-wrapped ELF")
    ap.add_argument("--hash-vaddr", type=lambda x: int(x, 0), default=0x4a500000,
                    help="Virtual/physical load address for hash segment")
    ap.add_argument("--image-id", type=lambda x: int(x, 0), default=21, help="MBN image ID (21=APPSBL)")
    ap.add_argument("--verify-stock", type=pathlib.Path,
                    help="Verify byte-for-byte hash segment generation against stock 0_APPSBL_uboot.bin")
    ap.add_argument("--self-test", action="store_true", help="Run synthetic round-trip self-test")
    args = ap.parse_args()

    if args.self_test:
        sys.exit(self_test())

    if args.verify_stock:
        data = args.verify_stock.read_bytes()
        _, _, _, phs = parse_elf_phdrs(data)
        h_off, h_sz = phs[1][1], phs[1][4]
        rebuilt = build_hash_segment(data, phs, image_id=args.image_id)
        actual = data[h_off:h_off + h_sz]
        if rebuilt != actual:
            print(f"[-] MISMATCH against {args.verify_stock}: len {len(rebuilt)} vs {len(actual)}", file=sys.stderr)
            sys.exit(1)
        print(f"[PASS] Byte-for-byte match ({len(rebuilt)} bytes) against {args.verify_stock} hash segment @ {h_off:#x}")
        sys.exit(0)

    if not args.input or not args.output:
        ap.error("--input and --output are required unless --self-test or --verify-stock is given")

    wrapped = wrap_elf_mbn_v6(args.input.read_bytes(), hash_vaddr=args.hash_vaddr, image_id=args.image_id)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(wrapped)
    _, _, _, wphs = parse_elf_phdrs(wrapped)
    print(f"[OK] Wrote {args.output} ({len(wrapped)} bytes, {len(wphs)} PHs, hash @ {wphs[1][2]:#x})")


if __name__ == "__main__":
    main()
