"""Miracle Warriors: AUTO BATTLE played in scripted battles, in both games.

    python -I Tools/sms/mw_battles.py <out dir> [-v] [scenario ...]

Each scenario starts a new game (the first 2770 frames of Tools/test_input/rand1.txt), pokes in a party, stands it on the
cell where the Skeleton waits (a battle at once), swaps the enemy's record for another one and presses PAUSE. It runs
three times on the same random numbers (SMS_FIXED_R=1): the PC build of the original game (AUTO BATTLE = C hooks,
mw_auto.c), Miracle Warriors Plus (the ROM's own code) and Plus in the interpreter (--interp). Compared: how every HP, EXP bar and the
character points change, step by step; for Plus recompiled / interpreted also the last frame's RAM without the stack
page. Checked: what each scenario expects (who attacks, talk, retreat, a warning). -v lists the end states.
Both games must be built. A picture of a scenario: run the exe on its press.txt / poke.txt with --dump-frame."""
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

P = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
NAME = 'Miracle Warriors - Seal of The Dark Lord (USA, Europe, Brazil) (En)'
ROM = os.path.join(P, 'ROMs', 'sms', NAME + '.sms')
PLUS = os.path.join(P, 'ROMs', 'sms', 'Patched', NAME + ' [Miracle Warriors Plus].sms')
PLUS_EXE = os.path.join(P, 'Games', 'sms', 'miracle-warriors-plus', 'build', 'MiracleWarriorsPlusRecomp.exe')
RUNS = {'pc': (os.path.join(P, 'Games', 'sms', 'miracle-warriors', 'build', 'MiracleWarriorsRecomp.exe'), ROM, []),
        'plus': (PLUS_EXE, PLUS, []), 'interp': (PLUS_EXE, PLUS, ['--interp'])}
START, FIGHT = 2840, 2860                      # the pokes, the battle's start (frames)
ATTACK = [0, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 19, 22, 25, 28, 32]      # the ROM's level tables $2694, $26C8
DEFENSE = [0, 2, 5, 9, 12, 16, 19, 23, 26, 30, 33, 37, 40, 44, 47, 50]
WEAPON_ID = {0: 0, 1: 1, 3: 2, 6: 3, 10: 4}

P1 = [dict(level=10, weapon=6), dict(level=9, weapon=6), dict(level=8, weapon=3), dict(level=7, weapon=3)]
WEAK = [dict(level=6, hp=5), dict(level=5, hp=4), dict(level=5, hp=6), dict(level=4, hp=4)]
# foe = monster number, mode 0 OFF / 1 EVEN / 2 BEST, press = {frames after FIGHT: keys}, n = frames, more = {frames after START:
# pokes}, want = who attacks (in this order, repeats left out; '' = nobody, the battle menu is open at the end) or the enemy's
# answer 'talk' / 'left' (retreated)
SCENARIOS = {
    'off':      dict(party=P1, foe=0x0D, mode=0, press={300: 'P'}, n=900, want=''),
    'even':     dict(party=P1, foe=0x0D, mode=1, press={300: 'P'}, n=2600, want='MEDI TREO'),        # TREO only once he can win
    'best':     dict(party=P1, foe=0x0D, mode=2, press={300: 'P'}, n=1700, want='HERO'),
    'early':    dict(party=P1, foe=0x0D, mode=1, press={60: 'P'}, n=900, want='MEDI TREO'),          # PAUSE before the menu is there
    'member':   dict(party=P1, foe=0x0D, mode=2, press={300: 'B', 400: 'P'}, n=900, want='HERO'),    # PAUSE in the second menu
    'monk':     dict(party=P1, foe=0x00, mode=1, press={300: 'P', 900: 'B', 1100: 'B'}, n=1300, want='talk'),
    'monkneg':  dict(party=P1, foe=0x00, mode=2, press={300: 'P'}, more={10: {0xC436: 0x00, 0xC437: 0x70}}, n=700, want='left'),
    'trader':   dict(party=P1, foe=0x32, mode=2, press={300: 'P', 900: 'B', 1100: 'B'}, n=1300, want='talk'),
    'points':   dict(party=P1, foe=0x0C, mode=2, press={300: 'P'}, n=900, want=''),                  # the Noguda costs points: a warning,
    'points2':  dict(party=P1, foe=0x0C, mode=2, press={300: 'P', 900: 'P'}, n=1500, want='HERO'),   # the next PAUSE goes on
    'skeleton': dict(party=P1, foe=0x36, mode=2, press={300: 'P'}, n=2000, want='GUY HERO'),         # GUY until the next hit could kill him
    'danger':   dict(party=WEAK, foe=0x25, mode=1, press={300: 'P'}, n=900, want=''),
    'danger2':  dict(party=WEAK, foe=0x25, mode=1, press={300: 'P', 480: 'P'}, n=900, want='HERO'),
    'flames':   dict(party=[dict(level=12, weapon=6), dict(level=11, weapon=6), dict(level=4, hp=6), dict(level=11, weapon=6)],
                     foe=0x02, mode=2, press={300: 'P'}, n=900, want=''),                            # it can hit everybody, MEDI is weak
    'takeover': dict(party=P1, foe=0x0D, mode=2, press={300: 'P', 900: 'A'}, n=1500, want='HERO', menu=True),
    'hero':     dict(party=[dict(level=3, weapon=1)], foe=0x07, mode=1, press={300: 'P'}, n=900, want='HERO'),
}
WHO = {0x0C: 'HERO', 0x0D: 'GUY', 0x0E: 'MEDI', 0x0F: 'TREO'}


def member(m, level, hp=None, weapon=0, bar=0):
    b, top = 0xC500 + 0x40 * m, 8 + 8 * level
    words = {2: ATTACK[level], 6: bar, 8: 128 * level, 0x0A: top if hp is None else hp, 0x0C: top, 0x10: weapon,
             0x12: 60 if weapon else 0, 0x14: 60 if weapon else 0}
    v = {b: 1, b + 1: level, b + 4: DEFENSE[level], b + 0x30: WEAPON_ID[weapon]}
    for o, w in words.items(): v[b + o], v[b + o + 1] = w & 255, w >> 8
    return v


def run(out, name, which, rom):
    sc = SCENARIOS[name]
    exe, romfile, extra = RUNS[which]
    d = os.path.join(out, name, which)
    os.makedirs(d, exist_ok=True)
    press = [l.strip() for l in open(os.path.join(P, 'Tools', 'test_input', 'rand1.txt')) if l[:1].isdigit() and int(l.split(':')[0]) < 2770]
    press.append('2770:')
    for f, k in sorted(sc['press'].items()): press += ['%d:%s' % (FIGHT + f, k), '%d:' % (FIGHT + f + 4)]
    v = {}
    for m, a in enumerate(sc['party']): v.update(member(m, **a))
    if which != 'pc': v.update({0xC4EF: sc['mode'], 0xC4FD: 1})                       # AUTO BATTLE, GAME = PLUS
    poke = ['%d:%X=%X' % (START, a, b) for a, b in v.items()]
    for f, more in sc.get('more', {}).items(): poke += ['%d:%X=%X' % (START + f, a, b) for a, b in more.items()]
    cell = next(t for t in range(80) if rom[0x3C37 + 2 * t] | rom[0x3C38 + 2 * t] << 8 == 0x3C1F)   # the Skeleton's cell type
    o = 7 * 0x4000 + 0x2D8 + 32 * sc['foe']
    poke += ['%d:C443=%X' % (FIGHT, cell), '%d:C443=20' % (FIGHT + 3), '%d:C15D=%X' % (FIGHT + 3, sc['foe'])]
    poke += ['%d:%X=%X' % (FIGHT + 3, 0xC140 + k, rom[o + k]) for k in range(24)]
    for file, lines in (('press.txt', press), ('poke.txt', poke), ('opt.ini', ['auto_battle = %d' % sc['mode']])):
        with open(os.path.join(d, file), 'w') as f: f.write('\n'.join(lines) + '\n')
    env = dict(os.environ, SMS_NO_SAVE='1', SMS_FIXED_R='1', MW_RAM_DUMP='ram.bin', MW_RAM_EVERY='1', MW_LOG='1', MW_QOL_INI='opt.ini')
    n = FIGHT + sc['n']
    t = subprocess.run([exe, romfile, '--frames', str(n), '--press-file', 'press.txt', '--poke-file', 'poke.txt'] + extra, cwd=d, env=env,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=300).stdout.decode('latin1')
    with open(os.path.join(d, 'out.txt'), 'w', encoding='utf-8') as f: f.write(t)
    ram = open(os.path.join(d, 'ram.bin'), 'rb').read()
    os.remove(os.path.join(d, 'ram.bin'))                                             # (some 40 MB)
    steps, did = [], []
    for f in range(FIGHT + 4, min(n, len(ram) // 8192)):
        s = ram[f * 8192:(f + 1) * 8192]
        word = lambda a: s[a] | s[a + 1] << 8
        x = [word(0x142)] + [word(0x50A + 64 * m) for m in range(4)] + [word(0x506 + 64 * m) for m in range(4)] + [word(0x436)]
        if not steps: steps = [[v] for v in x]
        for h, v in zip(steps, x):
            if h[-1] != v: h.append(v)
        w = WHO.get(s[0x475]) or ('talk' if s[0x476] == 7 else '')
        if s[0xD80] and w and (not did or did[-1] != w): did.append(w)
    s = ram[-8192:]
    menu = s[0xD80] != 0 and s[0x170:0x175] == b'\x07\x08\x09\x0A\x0B'
    if not s[0xD80] and not did and s[0x474] == 0: did = ['left']
    end = 'foe HP %d, party HP %s, EXP bars %s, points %d%s' % (s[0x142], [s[0x50A + 64 * m] for m in range(4)],
          [s[0x506 + 64 * m] | s[0x507 + 64 * m] << 8 for m in range(4)], (s[0x436] | s[0x437] << 8) - 32000, ', the menu is open' if menu else '')
    bad = t.count('[stack]') + (0 if 'dispatch misses: 0' in t else 1)
    return steps, ' '.join(did), menu, s[:0x1FA0], bad, end                           # (without the stack)


def main():
    args = [a for a in sys.argv[1:] if a != '-v']
    if not args: raise SystemExit(__doc__)
    out, names = os.path.abspath(args[0]), args[1:] or list(SCENARIOS)
    rom, failed = open(ROM, 'rb').read(), 0
    with ThreadPoolExecutor(max(2, (os.cpu_count() or 4) * 3 // 4)) as ex:
        jobs = {(n, w): ex.submit(run, out, n, w, rom) for n in names for w in RUNS}
        for n in names:
            pc, plus, interp = (jobs[n, w].result() for w in RUNS)
            sc = SCENARIOS[n]
            why = []
            if pc[0] != plus[0]: why.append('PC and Plus differ')
            if plus[0] != interp[0]: why.append('recompiled and interpreted differ')
            if plus[3] != interp[3]: why.append('the RAM differs at the end: ' + ' '.join('%04X' % (0xC000 + i) for i in range(0x1FA0) if plus[3][i] != interp[3][i])[:60])
            for w, r in (('pc', pc), ('plus', plus), ('interp', interp)):
                if r[4]: why.append('%s: misses or [stack] lines' % w)
                if r[1] != sc['want']: why.append('%s: "%s" instead of "%s"' % (w, r[1], sc['want']))
                if (sc['want'] == '' or sc.get('menu')) and not r[2]: why.append('%s: the menu is not open' % w)
            failed += bool(why)
            print('%-9s monster %02X %-5s %-10s %2d changes  %s' % (n, sc['foe'], ('OFF', 'EVEN', 'BEST')[sc['mode']], sc['want'] or 'menu',
                  sum(len(h) - 1 for h in plus[0]), '; '.join(why) or 'ok'))
            if '-v' in sys.argv: print('          ' + plus[5])
    print('%d scenarios, %d failed' % (len(names), failed))
    sys.exit(1 if failed else 0)


if __name__ == '__main__': main()
