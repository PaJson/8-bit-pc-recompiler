"""Phantasy Star Plus ROM maker: a small window (Python 3, tkinter, nothing else to install).

    python ps_plus_tool.py            (or double-click ps_plus_tool.py / start.cmd)

Choose your Phantasy Star (USA, Europe) (Rev A) ROM and, for FM sound, a ROM that has the Japanese sound
driver (Phantasy Star Japan, Japan Rev 1, SEGA AGES English or Japanese, Korea: the tool finds the driver by
its checksum). "Make" applies Phantasy Star Plus.bps (beside this file, in the folder above, or choose it) and writes the Plus ROM.
It is the same ROM the launcher makes (the launcher adds the FM sound the same way when it finds both ROMs).
Without the second ROM the Plus ROM plays the PSG; SOUND = FM in its OPTIONS needs the driver.
No game data is in the patch or in this tool: the ROM is made from the ones you choose.

Command line (no window):  python ps_plus_tool.py <Rev A ROM> [<ROM with the driver>] [-o <out .sms>] [-p <patch .bps>]
"""
import os, sys, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
for d in (HERE, os.path.dirname(HERE), os.path.join(HERE, '..')):      # apply_patch.py: here (release) or in Tools/
    if os.path.isfile(os.path.join(d, 'apply_patch.py')): sys.path.insert(0, d); break
import apply_patch                      # noqa: E402
import ps_fm                            # noqa: E402

CRC_REVA = 0x00BEF1D7
PATCH_NAME = 'Phantasy Star Plus.bps'
OUT_NAME = 'Phantasy Star (USA, Europe) (Rev A) [Phantasy Star Plus].sms'


def crc(b): return zlib.crc32(b) & 0xFFFFFFFF


def find_patch():
    for d in (HERE, os.path.join(HERE, '..'), os.path.join(HERE, '..', 'ROMs', 'sms', 'Patches'), os.path.join(HERE, '..', 'Patches', 'sms', 'PhantasyStar', 'dist'),
              os.path.join(HERE, '..', '..', 'Patches', 'sms', 'PhantasyStar', 'dist')):
        p = os.path.join(d, PATCH_NAME)
        if os.path.isfile(p): return os.path.normpath(p)
    return ''


def make(reva_path, driver_path, patch_path, out_path):
    """returns a message; raises ValueError with one that says what is wrong"""
    rom = open(reva_path, 'rb').read()
    if crc(rom) != CRC_REVA:
        raise ValueError('%s is not Phantasy Star (USA, Europe) (Rev A): its CRC32 is %08X, expected %08X.' % (os.path.basename(reva_path), crc(rom), CRC_REVA))
    if not patch_path or not os.path.isfile(patch_path): raise ValueError('The patch file %s is missing.' % PATCH_NAME)
    plus = apply_patch.apply_bps(open(patch_path, 'rb').read(), rom, False)
    note = 'PSG sound only (no second ROM chosen).'
    if driver_path:
        drv = ps_fm.find_driver(open(driver_path, 'rb').read())
        if not drv: raise ValueError('%s holds no Japanese sound driver.' % os.path.basename(driver_path))
        plus = ps_fm.add_fm(plus, drv)
        note = 'With FM sound: SOUND = FM in the OPTIONS.'
    open(out_path, 'wb').write(plus)
    return 'Wrote %s\nCRC32 %08X. %s' % (out_path, crc(plus), note)


def cli(args):
    out = patch = None; pos = []
    i = 0
    while i < len(args):
        if args[i] == '-o': out = args[i + 1]; i += 2
        elif args[i] == '-p': patch = args[i + 1]; i += 2
        else: pos.append(args[i]); i += 1
    if not 1 <= len(pos) <= 2: print(__doc__); return 2
    try:
        print(make(pos[0], pos[1] if len(pos) > 1 else '', patch or find_patch(), out or os.path.join(os.path.dirname(os.path.abspath(pos[0])), OUT_NAME)))
    except (ValueError, OSError) as e:
        print(e); return 1
    return 0


def gui():
    import tkinter as tk
    from tkinter import filedialog, messagebox
    root = tk.Tk(); root.title('Phantasy Star Plus ROM maker')
    v_reva, v_drv, v_patch = tk.StringVar(), tk.StringVar(), tk.StringVar(value=find_patch())
    ft = [('Master System ROM', '*.sms *.bin'), ('All files', '*.*')]

    def row(r, label, var, types, hint):
        tk.Label(root, text=label, anchor='w').grid(row=r * 2, column=0, sticky='w', padx=8, pady=(8, 0))
        tk.Entry(root, textvariable=var, width=60).grid(row=r * 2 + 1, column=0, padx=8, sticky='we')
        tk.Button(root, text='Choose...', command=lambda: var.set(filedialog.askopenfilename(title=label, filetypes=types) or var.get())).grid(row=r * 2 + 1, column=1, padx=8)
        tk.Label(root, text=hint, fg='#666', anchor='w').grid(row=r * 2, column=0, sticky='e', padx=8)

    row(0, 'Phantasy Star (USA, Europe) (Rev A) ROM:', v_reva, ft, 'required')
    row(1, 'ROM with the Japanese sound driver (FM):', v_drv, ft, 'optional')
    row(2, 'Phantasy Star Plus.bps:', v_patch, [('BPS patch', '*.bps'), ('All files', '*.*')], 'found beside this file')
    status = tk.Label(root, text='', justify='left', wraplength=520, anchor='w'); status.grid(row=7, column=0, columnspan=2, padx=8, pady=8, sticky='w')

    def go():
        if not v_reva.get(): messagebox.showerror('Phantasy Star Plus', 'Choose the Rev A ROM first.'); return
        out = filedialog.asksaveasfilename(title='Save the Plus ROM as', defaultextension='.sms', initialfile=OUT_NAME,
                                           initialdir=os.path.dirname(v_reva.get()), filetypes=[('Master System ROM', '*.sms')])
        if not out: return
        try: status.config(text=make(v_reva.get(), v_drv.get(), v_patch.get(), out), fg='#060')
        except (ValueError, OSError) as e: status.config(text=str(e), fg='#a00')

    tk.Button(root, text='Make the Plus ROM', command=go, width=24).grid(row=6, column=0, columnspan=2, pady=10)
    root.mainloop()


if __name__ == '__main__':
    if len(sys.argv) > 1: sys.exit(cli(sys.argv[1:]))
    gui()
