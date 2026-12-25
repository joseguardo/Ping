// Une esta ventana de VS Code con Ping por ~/.ping/ping.sock. Un mensaje JSON por línea.
// Nunca pulsa Intro: lo que se abre o se pega lo envía siempre el usuario.
const vscode = require("vscode"), net = require("net"), os = require("os"), path = require("path");
const SOCKET = path.join(process.env.PING_HOME ?? path.join(os.homedir(), ".ping"), "ping.sock"), CLAUDE = "anthropic.claude-code";
const nap = (ms) => new Promise((r) => setTimeout(r, ms));
const chat = () => /claudeVSCodePanel$/.test(vscode.window.tabGroups.activeTabGroup.activeTab?.input?.viewType ?? "");
const chats = () => vscode.window.tabGroups.all.flatMap((g) => g.tabs).filter((t) => /claudeVSCodePanel$/.test(t.input?.viewType ?? "")).length;
let sock, timer, last, closed = false, queue = Promise.resolve();

function hello() {
  const c = vscode.workspace.getConfiguration("claudeCode"), m = c.inspect("initialPermissionMode")?.globalValue;
  // Sin restricciones solo vale si la extensión lo permite. Sin ajuste, Claude usa el último modo, que no se puede saber.
  const mode = m === "manual" || (m === "bypassPermissions" && !c.get("allowDangerouslySkipPermissions")) ? "default" : m;
  return { editor: "hello", folders: (vscode.workspace.workspaceFolders ?? []).filter((f) => f.uri.scheme === "file").map((f) => f.uri.fsPath),
    focused: vscode.window.state.focused, mode: mode ?? "", claude: !!vscode.extensions.getExtension(CLAUDE) && !c.get("useTerminal") };
}
function send(o) { if (sock && !sock.connecting) sock.write(JSON.stringify(o) + "\n"); }
function update() { const h = hello(), k = JSON.stringify(h); if (k !== last) { last = k; send(h); } }

async function open(...args) {
  const x = vscode.extensions.getExtension(CLAUDE); if (!x) throw Error("sin Claude");
  if (!x.isActive) await x.activate();
  await vscode.commands.executeCommand("claude-vscode.editor.open", ...args);
}
async function until(f, ms) { for (let t = 0; t < ms; t += 50) { if (f()) return true; await nap(50); } return f(); }

async function obey(o) {
  if (o.do === "new") return open(undefined, o.prompt || undefined);
  if (o.do === "show") return open(o.session);
  if (o.do !== "paste") throw Error("orden desconocida");
  const n = chats(); await open(o.session);
  if (chats() > n) throw Error("la sesión se está cargando");
  if (!await until(() => vscode.window.state.focused && chat(), 2000)) throw Error("el chat no está delante");
  await nap(400);   // el campo de texto toma el foco poco después que la pestaña
  if (!vscode.window.state.focused || !chat()) throw Error("el chat no está delante");
  if (await vscode.env.clipboard.readText() !== o.text) throw Error("el portapapeles ha cambiado");
  await vscode.commands.executeCommand("editor.action.clipboardPasteAction");
}
function take(line) {
  let o; try { o = JSON.parse(line); } catch { return; }
  if (!o || typeof o.id !== "string") return;
  // De una en una: dos órdenes a la vez se quitarían el foco.
  queue = queue.then(() => obey(o)).then(() => send({ editor: "ack", id: o.id, ok: true }), (e) => send({ editor: "ack", id: o.id, ok: false, error: String(e?.message ?? e) }));
}
function connect() {
  if (closed) return;
  let buf = ""; const s = net.createConnection(SOCKET); sock = s; s.setEncoding("utf8");
  s.on("connect", () => { last = undefined; update(); });
  s.on("data", (d) => { buf += d; const l = buf.split("\n"); buf = l.pop(); l.forEach(take); });
  s.on("error", () => {});   // Ping está cerrado: se reintenta
  s.on("close", () => { if (sock === s) sock = undefined; if (!closed) timer = setTimeout(connect, 2000); });
}
exports.activate = (ctx) => {
  ctx.subscriptions.push(vscode.window.onDidChangeWindowState(update), vscode.workspace.onDidChangeWorkspaceFolders(update), vscode.workspace.onDidChangeConfiguration(update), vscode.extensions.onDidChange(update));
  connect();
};
exports.deactivate = () => { closed = true; clearTimeout(timer); sock?.destroy(); };
