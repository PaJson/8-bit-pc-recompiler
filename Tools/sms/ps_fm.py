"""Phantasy Star Plus with FM sound: put the Japanese sound driver into the Plus ROM.

    python -I Tools/sms/ps_fm.py <Plus .sms> <ROM with the Japanese driver> [-o <out .sms>]

The Plus patch (Tools/sms/ps_build_patch.py, or its .bps) leaves bank 44 empty ($FF): room for the
Japanese sound driver, the one 16 KB bank (CRC32 CFACAEB8) of Phantasy Star (Japan), (Japan) (Rev 1),
the SEGA AGES releases (English, Japanese) and the Korean one. The patch itself holds none of it: this
copies the bank from your own ROM. The header checksum covers only the first 256 KB and stays as it is.
The launcher does the same (Launcher/launcher.c); both make the same ROM.
"""
import sys, os, zlib

DRIVER_CRC = 0xCFACAEB8        # the Japanese sound driver bank
FM_BANK = 44                   # where the Plus ROM keeps it
BANK = 0x4000
PLUS_SIZE = 0x100000


def crc(b): return zlib.crc32(b) & 0xFFFFFFFF


def find_driver(rom):
    """the Japanese sound driver bank (16 KB) in a ROM image, or None"""
    for o in range(0, len(rom) - BANK + 1, BANK):
        if crc(rom[o:o + BANK]) == DRIVER_CRC: return bytes(rom[o:o + BANK])
    return None


def has_fm(plus):
    """True when the Plus ROM already holds a driver in its FM bank"""
    return len(plus) == PLUS_SIZE and crc(plus[FM_BANK * BANK:(FM_BANK + 1) * BANK]) == DRIVER_CRC


def add_fm(plus, driver):
    """the Plus ROM with the driver in the FM bank"""
    if len(plus) != PLUS_SIZE: raise ValueError('not a Phantasy Star Plus ROM (%d bytes, expected %d)' % (len(plus), PLUS_SIZE))
    if len(driver) != BANK or crc(driver) != DRIVER_CRC: raise ValueError('not the Japanese sound driver')
    out = bytearray(plus)
    out[FM_BANK * BANK:(FM_BANK + 1) * BANK] = driver
    return bytes(out)


def find_driver_rom(root):
    """the first ROM below `root` (not its Patches / Patched folders) that holds the driver: (path, bank bytes) or None"""
    for dp, dn, fn in os.walk(root):
        if os.path.basename(dp) in ('Patches', 'Patched'): dn[:] = []; continue
        for f in sorted(fn):
            if not f.lower().endswith(('.sms', '.bin')): continue
            p = os.path.join(dp, f)
            try:
                if os.path.getsize(p) > 4 << 20: continue
                d = find_driver(open(p, 'rb').read())
            except OSError: continue
            if d: return p, d
    return None


def main(argv):
    args = list(argv); out = None
    if '-o' in args:
        i = args.index('-o'); out = args[i + 1]; del args[i:i + 2]
    if len(args) != 2:
        print(__doc__); return 2
    plus = open(args[0], 'rb').read()
    drv = find_driver(open(args[1], 'rb').read())
    if not drv: print('%s holds no Japanese sound driver (bank CRC32 %08X)' % (args[1], DRIVER_CRC)); return 1
    res = add_fm(plus, drv)
    out = out or os.path.splitext(args[0])[0] + ' (FM).sms'
    open(out, 'wb').write(res)
    print('wrote %s (CRC32 %08X)' % (out, crc(res)))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
