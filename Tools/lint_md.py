"""lint_md.py - check Markdown files with the rules of VS Code's markdownlint extension, without opening them in VS Code.

    python -I Tools/lint_md.py [<file.md>...]      default: every .md file that is new or changed against origin/main

The installed extension (DavidAnson.vscode-markdownlint) does the work itself, so the findings are those the editor
would underline, with the settings in .markdownlint-cli2.jsonc. VS Code's program is only used to run its code
(ELECTRON_RUN_AS_NODE; no window, no focus, no Node.js needed). Exit code 0 = clean, 1 = findings, 2 = could not check.
"""
import glob, os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def git(*args):
    r = subprocess.run(["git", "-C", ROOT, *args], capture_output=True, text=True, encoding="utf-8")
    return r.stdout.split("\0") if r.returncode == 0 else []


def changed():
    base = (git("merge-base", "HEAD", "origin/main") or ["HEAD"])[0].strip() or "HEAD"
    names = git("diff", "--name-only", "-z", "--diff-filter=d", base) + git("ls-files", "-z", "--others", "--exclude-standard")
    return sorted({os.path.join(ROOT, n) for n in names if n.lower().endswith(".md")})


def vs_code():
    beside = shutil.which("code")                                # <VS Code>/bin/code(.cmd)
    places = [os.path.dirname(os.path.dirname(beside))] if beside else []
    places += [os.path.join(os.environ.get(v, ""), d, "Microsoft VS Code") for v, d in (("LOCALAPPDATA", "Programs"), ("ProgramFiles", ""))]
    return next((p for p in (os.path.join(d, "Code.exe") for d in places) if os.path.isfile(p)), None)


def extension():
    found = glob.glob(os.path.join(glob.escape(os.path.expanduser("~")), ".vscode", "extensions", "davidanson.vscode-markdownlint-*"))
    return max(found, key=lambda p: [int(n) for n in re.findall(r"\d+", os.path.basename(p))], default=None)


def main():
    if any(a.startswith("-") for a in sys.argv[1:]):
        sys.exit(__doc__)
    files = [os.path.abspath(a) for a in sys.argv[1:]] or changed()
    if not files:
        print("no Markdown file is new or changed")
        return 0
    exe, ext = vs_code(), extension()
    if not exe or not ext:
        print("VS Code or its markdownlint extension was not found: nothing checked")
        return 2
    gone = [f for f in files if not os.path.isfile(f)]
    if gone:
        print("no such file: " + ", ".join(gone))
        return 2
    show = [os.path.relpath(f, ROOT) if f.lower().startswith(ROOT.lower() + os.sep) else f for f in files]
    r = subprocess.run([exe, os.path.join(ROOT, "Tools", "lint_md.js"), ext, ROOT, *show], cwd=ROOT, env=dict(os.environ, ELECTRON_RUN_AS_NODE="1"),
                       capture_output=True, text=True, encoding="utf-8", errors="replace")      # (a window program has no console: its text comes through a pipe)
    print((r.stdout + r.stderr).strip() or "no answer (exit code %d)" % r.returncode)
    return r.returncode if r.returncode in (0, 1) and r.stdout else 2


if __name__ == "__main__":
    sys.exit(main())
