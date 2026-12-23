"""The time between frame interrupts (VBL) in a run's SMS_IRQ_TRACE lines ('[irq] f=N from=PC src=VBL ... line=L'),
in screen lines (frame x 262 + line): 262 = one frame; more than 1.5 frames = a music tick late, 2 or more = one
lost (MAP's long work must leave interrupts on, or the music stutters).

usage: python -I irqgap.py <file with the runner's messages, e.g. t_map.py's .err> [first frame] [last frame]"""
import re
import sys

if len(sys.argv) < 2:
    sys.exit(__doc__)
lo = int(sys.argv[2]) if len(sys.argv) > 2 else 0
hi = int(sys.argv[3]) if len(sys.argv) > 3 else 1 << 30
ev = []
for ln in open(sys.argv[1], errors="replace"):
    m = re.match(r"\[irq\] f=(\d+) from=(\w+) src=(\w+).* line=(-?\d+)", ln)
    if not m or m[3] != "VBL":
        continue
    f = int(m[1])
    if lo <= f <= hi:
        ev.append((f * 262 + int(m[4]), f, m[2]))
if len(ev) < 2:
    sys.exit("fewer than 2 frame interrupts in the range (run with SMS_IRQ_TRACE=1)")
frames = (ev[-1][0] - ev[0][0]) / 262
print("%d interrupts in %.1f frames (lost: %.1f)" % (len(ev), frames, frames + 1 - len(ev)))
gaps = [(ev[i][0] - ev[i - 1][0], ev[i][1], ev[i][2]) for i in range(1, len(ev))]
big = [g for g in gaps if g[0] > 262 * 1.5]
print("gaps > 1.5 frames: %d" % len(big))
for g, f, pc in big[:40]:
    print("  frame %d: %.2f frames (taken at %s)" % (f, g / 262, pc))
