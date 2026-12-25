// Prueba de viabilidad: ¿se puede abrir, rellenar y pegar en el chat de Claude desde otra extensión?
// Se lanza con spike/vscode/run.py. Lee el campo de texto por el puerto de depuración.
const vscode = require("vscode"), fs = require("fs"), os = require("os"), path = require("path");
const run = (c, ...a) => vscode.commands.executeCommand(c, ...a), clip = vscode.env.clipboard;
const nap = (ms) => new Promise((r) => setTimeout(r, ms));
const root = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath;
const tab = () => { const t = vscode.window.tabGroups.activeTabGroup.activeTab; return t && { label: t.label, type: t.input?.viewType }; };
const sessions = () => { const d = path.join(os.homedir(), ".claude/sessions"); return fs.readdirSync(d).filter((f) => f.endsWith(".json")).flatMap((f) => { try { const j = JSON.parse(fs.readFileSync(path.join(d, f))); return fs.realpathSync(j.cwd) === fs.realpathSync(root) ? [j.sessionId] : []; } catch { return []; } }); };
// El texto y el foco se leen por el puerto de depuración (dom.js), sin tocar la página.
const read = () => new Promise((r) => require("child_process").execFile("node", [path.join(__dirname, "dom.js"), process.env.PING_SPIKE_PORT], { timeout: 8000 }, (e, o) => { try { r(JSON.parse(o)); } catch { r(String(e || o)); } }));
async function paste(t) { await clip.writeText(t); await run("editor.action.clipboardPasteAction"); await nap(500); }
async function fresh(prompt) {
  const old = sessions(), t0 = Date.now(); await run("claude-vscode.editor.open", undefined, prompt);
  const ms = Date.now() - t0; let id; for (let i = 0; i < 40 && !id; i++) { await nap(250); id = sessions().find((s) => !old.includes(s)); }
  await nap(2500); return { id, ms, seen: Date.now() - t0 - 2500, tab: tab() };
}
exports.activate = async () => {
  const out = path.join(root ?? os.tmpdir(), "resultado.json"), r = { steps: [] }, log = (n, x) => { r.steps.push({ n, focused: vscode.window.state.focused, ...x }); fs.writeFileSync(out, JSON.stringify(r, null, 1)); };
  const before = await clip.readText();
  try {
    await nap(3000);
    const a = await fresh(); const f = await read(); await paste("UNO"); log("1 abrir vacía y pegar", { ...a, before: f, text: await read() });
    const b = await fresh("texto de prueba"); log("2 abrir con prompt", { ...b, text: await read() });
    await run("claude-vscode.editor.open", a.id); await nap(1500); const t = tab(); await paste("TRES"); log("3 volver a la primera y pegar", { tab: t, text: await read() });
    await run("claude-vscode.editor.open", b.id); await nap(1500); log("4 la segunda no ha cambiado", { tab: tab(), text: await read() });
  } catch (e) { log("error", { error: String(e) }); } finally { await clip.writeText(before); r.done = true; fs.writeFileSync(out, JSON.stringify(r, null, 1)); }
};
