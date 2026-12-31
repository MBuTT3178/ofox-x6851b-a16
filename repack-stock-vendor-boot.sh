#!/usr/bin/env bash
# ============================================================================
# repack-stock-vendor-boot.sh — Repack OrangeFox vendor_ramdisk01 onto the
# stock A16 vendor_boot.img base for Infinix Note 40 Pro+ 5G (X6851B, MT6855).
#
# Preserves:
#   - vendor_ramdisk00 (frag0, platform, type 1) from MODBASE untouched —
#     stock modules/fstab/stock recovery init/HALs — so normal Android boot
#     is unaffected.
#   - The freshly compiled OrangeFox vendor_ramdisk01 (frag1, recovery, type 2)
#     from FRESH, overlaid onto frag0 in recovery mode (fresh frag1 files
#     override same-path frag0 files; frag0 files absent from frag1 remain).
#   - Exact stock header / DTB / bootconfig verbatim; only ram size, fragment
#     table offsets and AVB0/AVBf footer relocated.
#   - Exact 64 MiB (67,108,864 B) vendor_boot v4 layout.
#
# Usage (from the device tree, after `mka vendorbootimage`):
#   MODBASE=/path/to/stock/vendor_boot.img \
#   FRESH=$TOP/out/target/product/X6851B/vendor_boot.img \
#   OUTIMG=out.img \
#   bash device/infinix/X6851B/repack-stock-vendor-boot.sh
#
#   --no-overlay   Round-trip test: rebuild from MODBASE without applying the
#                  device-tree overlay (validates header/table/AVB/CPIO pipeline).
#
# Optional env vars: MODBASE, FRESH, OUTIMG, DEVICE_TREE (defaults to script
# dir), NO_OVERLAY (1 = round-trip test).
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEVICE_TREE="${DEVICE_TREE:-$SCRIPT_DIR}"
MODBASE="${MODBASE:-$DEVICE_TREE/ofox_X6851B-vendor_boot.img}"
FRESH="${FRESH:-}"
OUTIMG="${OUTIMG:-$DEVICE_TREE/ofox_X6851B-vendor_boot-repacked.img}"
NO_OVERLAY="${NO_OVERLAY:-0}"

for cmd in lz4 cpio python3; do
    command -v "$cmd" >/dev/null || { echo "ERROR: $cmd not found" >&2; exit 1; }
done
[ -f "$MODBASE" ] || { echo "ERROR: missing MODBASE $MODBASE" >&2; exit 1; }
if [ "$NO_OVERLAY" != "1" ]; then
    [ -n "$FRESH" ] && [ -f "$FRESH" ] || { echo "ERROR: missing FRESH $FRESH" >&2; exit 1; }
fi

python3 - "$MODBASE" "$FRESH" "$OUTIMG" "$DEVICE_TREE" "$NO_OVERLAY" <<'PYEOF'
import os, re, shutil, struct, subprocess, sys, tempfile
from pathlib import Path

modbase_p = Path(sys.argv[1])
fresh_p = Path(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2] else None
out_p = Path(sys.argv[3])
dt_dir = Path(sys.argv[4])
no_overlay = sys.argv[5] == "1"

PAGE_SZ = 4096
LIMIT_MARGIN = 0  # bytes reserved below AVB0 for safety

def align(n, a=PAGE_SZ):
    return (n + a - 1) & ~(a - 1)

def parse_vboot_v4(blob: bytes, label: str):
    if blob[:8] != b"VNDRBOOT":
        raise SystemExit(f"ERROR: {label} is not a VNDRBOOT image")
    _, hdr_ver, page_sz, _, _, ram_sz = struct.unpack_from("<8s5I", blob, 0)
    if hdr_ver != 4:
        raise SystemExit(f"ERROR: {label} header_version={hdr_ver} (expected 4)")
    _, _, hdr_sz, dtb_sz, _, vrt_sz, vrt_num, vrt_entry_sz, bootcfg_sz = struct.unpack_from("<I16sIIQIIII", blob, 2076)
    o_ram = align(hdr_sz)
    o_dtb = o_ram + align(ram_sz)
    o_vrt = o_dtb + align(dtb_sz)
    o_bc = o_vrt + align(vrt_sz)
    frags = []
    for i in range(vrt_num):
        fsz, foff, ftype = struct.unpack_from("<III", blob, o_vrt + i * vrt_entry_sz)
        frags.append({"size": fsz, "offset": foff, "type": ftype,
                      "data": blob[o_ram + foff : o_ram + foff + fsz]})
    return {
        "page_sz": page_sz, "hdr_sz": hdr_sz, "dtb_sz": dtb_sz,
        "vrt_sz": vrt_sz, "vrt_num": vrt_num, "vrt_entry_sz": vrt_entry_sz,
        "bootcfg_sz": bootcfg_sz, "o_ram": o_ram, "o_dtb": o_dtb,
        "o_vrt": o_vrt, "o_bc": o_bc,
        "dtb": blob[o_dtb : o_dtb + dtb_sz],
        "vrt": bytearray(blob[o_vrt : o_vrt + vrt_sz]),
        "bootcfg": blob[o_bc : o_bc + bootcfg_sz],
        "frags": frags,
    }

base_bytes = modbase_p.read_bytes()
base = parse_vboot_v4(base_bytes, "MODBASE")

if base["vrt_num"] < 1:
    raise SystemExit("ERROR: MODBASE has no ramdisk fragments")

# ── Locate recovery (type=2) fragment in FRESH, else last fragment ──
rec_frag = None
if fresh_p and not no_overlay:
    fresh_bytes = fresh_p.read_bytes()
    fresh = parse_vboot_v4(fresh_bytes, "FRESH")
    for f in fresh["frags"]:
        if f["type"] == 2:
            rec_frag = f["data"]
            break
    if rec_frag is None:
        rec_frag = fresh["frags"][-1]["data"]
    print(f"  [+] FRESH: {fresh['vrt_num']} fragments; recovery fragment {len(rec_frag)} B")

# ── Decompress + overlay recovery ramdisk ──
with tempfile.TemporaryDirectory(prefix="x6851b_repack_") as td:
    td = Path(td)
    rec_dir = td / "rec_root"
    rec_dir.mkdir()

    if rec_frag is not None and not no_overlay:
        rec_cpio = td / "rec.cpio"
        subprocess.run(["lz4", "-d", "-c"], input=rec_frag, stdout=open(rec_cpio, "wb"), check=True)
        subprocess.run(["cpio", "-idm", "--no-absolute-filenames"], cwd=rec_dir,
                       stdin=open(rec_cpio, "rb"), check=True, stderr=subprocess.DEVNULL)

        # ── Overlay device/infinix/X6851B/recovery/root (entire tree) ──
        overlay_root = dt_dir / "recovery" / "root"
        if overlay_root.is_dir():
            for src in overlay_root.rglob("*"):
                rel = src.relative_to(overlay_root)
                dst = rec_dir / rel
                if src.is_dir():
                    dst.mkdir(parents=True, exist_ok=True)
                    continue
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(src, dst)
                # Normalize modes: scripts/bins 0755, data/rcs/libs/xml 0644
                name = src.name
                is_exec = name.endswith(".sh") or src.is_symlink() is False and (
                    name.endswith(".rc") is False and not name.endswith(".xml")
                    and not name.endswith(".bin") and not name.endswith(".so")
                    and not name.endswith(".drbin") and not name.endswith(".tlbin")
                    and not name.endswith(".tabin"))
                # Executables: .sh, files in bin/hw, and known binaries
                if (name.endswith(".sh") or
                    "/system/bin/" in str(src) or "/vendor/bin/" in str(src)
                    or src.parent.name in ("bin", "hw")):
                    os.chmod(dst, 0o755)
                else:
                    os.chmod(dst, 0o644)
            print(f"  [+] Overlaid {overlay_root} onto recovery ramdisk")

        # ── Neutralize duplicate service/hlthchrg rcs & servicemanager.recovery.rc ──
        neutralize = [
            rec_dir / "init.recovery.service.rc",
            rec_dir / "init.recovery.hlthchrg.rc",
            rec_dir / "system/etc/init/servicemanager.recovery.rc",
        ]
        for nf in neutralize:
            if nf.exists() or nf.is_symlink():
                nf.unlink()
                nf.parent.mkdir(parents=True, exist_ok=True)
                nf.write_text("# neutralized by repack-stock-vendor-boot.sh\n")
                os.chmod(nf, 0o644)
                print(f"  [+] Neutralized {nf.name}")

        # ── Delete dead HIDL boot@1.{0,1,2} / health@2.{0,1} stubs ──
        dead = []
        for ver in ("1.0", "1.1", "1.2"):
            dead += [
                rec_dir / f"system/etc/init/android.hardware.boot@{ver}-service.rc",
                rec_dir / f"system/bin/android.hardware.boot@{ver}-service",
            ]
        for ver in ("2.0", "2.1"):
            dead += [
                rec_dir / f"system/etc/init/android.hardware.health@{ver}-service.rc",
                rec_dir / f"system/bin/android.hardware.health@{ver}-service",
            ]
        dead.append(rec_dir / "vendor/etc/vintf/manifest/android.hardware.health@2.1.xml")
        for d in dead:
            if d.exists() or d.is_symlink():
                d.unlink()
                print(f"  [+] Deleted dead {d.relative_to(rec_dir)}")

        # ── Ensure /sbin helpers executable ──
        sbin_dir = rec_dir / "sbin"
        if sbin_dir.is_dir():
            for entry in sbin_dir.iterdir():
                if entry.is_file() and not entry.is_symlink() and not entry.name.endswith(".xml"):
                    os.chmod(entry, 0o755)

        # ── Repack recovery ramdisk (frag1) ──
        file_list = subprocess.check_output(
            ["sh", "-c", "find . | sed 's|^\\./||' | grep -v '^\\.$' | sort"], cwd=rec_dir)
        cpio_out = subprocess.check_output(
            ["cpio", "-H", "newc", "-o", "-R", "0:0"], cwd=rec_dir, input=file_list,
            stderr=subprocess.DEVNULL)
        new_f1_lz4 = subprocess.check_output(
            ["lz4", "-l", "-12", "--favor-decSpeed", "-c"], input=cpio_out)
    else:
        # Round-trip test: reuse MODBASE frag1 verbatim
        new_f1_lz4 = base["frags"][-1]["data"]
        print("  [+] Round-trip test (--no-overlay): reusing MODBASE fragments verbatim")

    # ── Keep frag0 untouched; recompress -12 only if needed to fit 64 MiB ──
    f0_lz4 = base["frags"][0]["data"]
    f1_lz4 = new_f1_lz4

    def calc_end(f0_len, f1_len):
        o_ram = base["o_ram"]
        o_dtb = o_ram + align(f0_len + f1_len)
        o_vrt = o_dtb + align(base["dtb_sz"])
        o_bc = o_vrt + align(base["vrt_sz"])
        return o_bc + align(base["bootcfg_sz"])

    # AVB footer at file end (64 B). Detect AVB0 payload.
    avbf_idx = len(base_bytes) - 64
    has_avbf = (len(base_bytes) == 67108864
                and base_bytes[avbf_idx : avbf_idx + 4] == b"AVBf")
    avb0_sz = 0
    old_vb_off = 0
    if has_avbf:
        _, old_vb_off, avb0_sz = struct.unpack_from(">QQQ", base_bytes, avbf_idx + 12)
        if base_bytes[old_vb_off : old_vb_off + 4] != b"AVB0":
            has_avbf = False

    limit = (avbf_idx - avb0_sz) if has_avbf else 67108864

    if calc_end(len(f0_lz4), len(f1_lz4)) > limit:
        print("  [*] Recompressing frag0 with lz4 -l -12 for extra headroom...")
        f0_raw = subprocess.check_output(["lz4", "-d", "-c"], input=f0_lz4)
        f0_lz4 = subprocess.check_output(
            ["lz4", "-l", "-12", "--favor-decSpeed", "-c"], input=f0_raw)

    new_f0_sz = len(f0_lz4)
    new_f1_sz = len(f1_lz4)
    new_ram_sz = new_f0_sz + new_f1_sz
    o_ram = base["o_ram"]
    new_o_dtb = o_ram + align(new_ram_sz)
    new_o_vrt = new_o_dtb + align(base["dtb_sz"])
    new_o_bc = new_o_vrt + align(base["vrt_sz"])
    new_end = new_o_bc + align(base["bootcfg_sz"])

    print(f"=== sizes ===")
    print(f"  frag0 (stock platform): {new_f0_sz} B ({new_f0_sz/1048576:.2f} MiB)")
    print(f"  frag1 (OrangeFox recovery): {new_f1_sz} B ({new_f1_sz/1048576:.2f} MiB)")
    print(f"  payload end:            {new_end} B ({new_end/1048576:.2f} MiB) | limit: {limit} B")
    if new_end > limit:
        raise SystemExit(f"ERROR: Image overflows 64 MiB vendor_boot by {new_end - limit} bytes!")

    # Preserve the exact 64 MiB padded image size (also for patched bases
    # without an AVB footer, so trailing bytes from the previous image are
    # fully overwritten when flashing).
    out_len = len(base_bytes) if len(base_bytes) == 67108864 else new_end
    out_vb = bytearray(out_len)
    out_vb[: base["hdr_sz"]] = base_bytes[: base["hdr_sz"]]
    struct.pack_into("<I", out_vb, 24, new_ram_sz)
    out_vb[o_ram : o_ram + new_f0_sz] = f0_lz4
    out_vb[o_ram + new_f0_sz : o_ram + new_ram_sz] = f1_lz4
    out_vb[new_o_dtb : new_o_dtb + base["dtb_sz"]] = base["dtb"]
    vrt = bytearray(base["vrt"])
    struct.pack_into("<II", vrt, 0, new_f0_sz, 0)
    struct.pack_into("<II", vrt, base["vrt_entry_sz"], new_f1_sz, new_f0_sz)
    out_vb[new_o_vrt : new_o_vrt + base["vrt_sz"]] = vrt
    if base["bootcfg_sz"]:
        out_vb[new_o_bc : new_o_bc + base["bootcfg_sz"]] = base["bootcfg"]

    if has_avbf:
        out_vb[new_end : new_end + avb0_sz] = base_bytes[old_vb_off : old_vb_off + avb0_sz]
        out_vb[avbf_idx:] = base_bytes[avbf_idx:]
        struct.pack_into(">QQ", out_vb, avbf_idx + 12, new_end, new_end)
        print(f"  [+] Relocated AVB0 ({avb0_sz} B) + AVBf footer (exact 64 MiB = {len(out_vb)} B)")

    out_p.write_bytes(out_vb)
    print(f"=== DONE: {out_p} ({len(out_vb)} B) ===")
PYEOF
