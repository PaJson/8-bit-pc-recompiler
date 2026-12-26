// lint_md.js <extension folder> <project folder> <file.md>... : started by lint_md.py (see there)
//
// The markdownlint extension of VS Code (DavidAnson.vscode-markdownlint) checks the documents it is shown and hands
// the findings back to the editor. Here it runs without the editor: this file stands in for the module "vscode",
// shows it the files as open documents and prints what comes back. Only what the check needs is real, the rest does nothing.
"use strict";
const fs = require("node:fs"), path = require("node:path"), Module = require("node:module");
const [ext, root, ...files] = process.argv.slice(2);
const pkg = JSON.parse(fs.readFileSync(path.join(ext, "package.json"), "utf8"));
const settings = Object.assign({}, ...[].concat(pkg.contributes.configuration).map(c => c.properties));      // the extension's defaults

class Uri {
    constructor(scheme, authority, p) { this.scheme = scheme; this.authority = authority; this.path = scheme === "file" && !p.startsWith("/") ? "/" + p : p; }
    static file(f) { return new Uri("file", "", f.replace(/\\/g, "/")); }
    static parse(s) { const m = /^([a-z][\w+.-]*):(?:\/\/([^/]*))?(.*)$/i.exec(s); return m ? new Uri(m[1], m[2] || "", m[3]) : Uri.file(s); }
    static joinPath(u, ...parts) { return new Uri(u.scheme, u.authority, path.posix.join(u.path, ...parts)); }
    with(c) { return new Uri(c.scheme ?? this.scheme, c.authority ?? this.authority, c.path ?? this.path); }
    get fsPath() { return /^\/[a-z]:/i.test(this.path) ? path.normalize(this.path.slice(1)) : path.normalize(this.path); }
    toString() { return `${this.scheme}://${this.authority}${this.path}`; }
}
class Position { constructor(line, character) { this.line = line; this.character = character; } with(l, c) { return new Position(l ?? this.line, c ?? this.character); } }
class Range { constructor(start, end) { this.start = start; this.end = end; } with(s, e) { return new Range(s ?? this.start, e ?? this.end); } }
class Diagnostic { constructor(range, message, severity) { Object.assign(this, { range, message, severity }); } }
class Nothing { constructor() { this.event = () => {}; } fire() {} dispose() {} }
const nothing = () => new Nothing();
const kind = { append: () => kind };

function open(file) {
    const text = fs.readFileSync(file, "utf8"), lines = text.split(/\r\n|\r|\n/);
    return { uri: Uri.file(path.resolve(file)), languageId: "markdown", getText: () => text, lineCount: lines.length,
             lineAt: n => ({ text: lines[n], range: new Range(new Position(n, 0), new Position(n, lines[n].length)) }) };
}
const docs = files.map(open), folder = { uri: Uri.file(path.resolve(root)), name: path.basename(root), index: 0 };
const left = new Set(docs.map(d => d.uri.toString())), found = new Map();
function done(uri, list) {
    if (!left.delete(uri.toString())) return;
    found.set(uri.toString(), list);
    if (left.size) return;
    let n = 0;
    docs.forEach((d, i) => {
        for (const x of found.get(d.uri.toString())) { n++; console.log(`${files[i]}:${x.range.start.line + 1}:${x.range.start.character + 1} ${x.message}`); }
    });
    console.log(`${docs.length} file${docs.length === 1 ? "" : "s"} checked, ${n} finding${n === 1 ? "" : "s"} (markdownlint ${pkg.version})`);
    process.exit(n ? 1 : 0);
}
const vscode = {
    Uri, Position, Range, Diagnostic, Selection: Range, EventEmitter: Nothing, RelativePattern: Nothing, Task: Nothing, CustomExecution: Nothing, CodeAction: Nothing,
    CodeActionKind: { QuickFix: kind, SourceFixAll: kind }, DiagnosticSeverity: { Error: 0, Warning: 1, Information: 2, Hint: 3 }, TaskScope: { Workspace: 2 },
    commands: { registerCommand: nothing }, extensions: { getExtension: () => undefined }, tasks: { registerTaskProvider: nothing },
    languages: { registerCodeActionsProvider: nothing, registerDocumentRangeFormattingEditProvider: nothing,
                 createDiagnosticCollection: () => ({ set: done, delete() {}, clear() {}, dispose() {} }) },
    window: { activeTextEditor: undefined, visibleTextEditors: docs.map(document => ({ document })),
              createOutputChannel: () => ({ appendLine(t) { if (/\] ERROR/.test(t)) { console.error(t); process.exit(2); } }, show() {}, dispose() {} }),
              onDidChangeActiveTextEditor: nothing, onDidChangeTextEditorSelection: nothing, onDidChangeVisibleTextEditors: nothing },
    workspace: {
        isTrusted: true, workspaceFolders: [folder], getWorkspaceFolder: () => folder, createFileSystemWatcher: () => ({ onDidCreate: nothing, onDidChange: nothing, onDidDelete: nothing, dispose() {} }),
        getConfiguration: section => ({ get: (k, other) => settings[`${section}.${k}`]?.default ?? other, inspect: () => undefined }),
        onDidOpenTextDocument: nothing, onDidChangeTextDocument: nothing, onDidSaveTextDocument: nothing, onDidCloseTextDocument: nothing,
        onDidChangeConfiguration: nothing, onDidGrantWorkspaceTrust: nothing, onDidChangeWorkspaceFolders: nothing,
        fs: {
            stat: async u => { const s = await fs.promises.stat(u.fsPath); return { type: s.isDirectory() ? 2 : 1, ctime: s.ctimeMs, mtime: s.mtimeMs, size: s.size }; },
            readFile: u => fs.promises.readFile(u.fsPath),
            readDirectory: async u => (await fs.promises.readdir(u.fsPath, { withFileTypes: true })).map(e => [e.name, e.isDirectory() ? 2 : 1])
        }
    }
};
const load = Module._load;
Module._load = (name, ...rest) => name === "vscode" ? vscode : load(name, ...rest);
setTimeout(() => { console.error(`no answer from the extension for: ${[...left].join(", ")}`); process.exit(2); }, 60000).unref();
require(path.join(ext, pkg.main)).activate({ subscriptions: [] });
const wait = setInterval(() => {}, 1000);                                   // (keeps the program alive until the last answer)
