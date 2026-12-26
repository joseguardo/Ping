#!/usr/bin/env python3
"""Instala Ping (o lo quita con --uninstall). Se puede repetir sin duplicar nada.
--dry-run enseña los cambios sin hacerlos. --no-launch no toca el arranque automático."""
import json, os, plistlib, shutil, signal, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); H = os.path.expanduser("~")
UN, DRY, NOL = (f in sys.argv for f in ("--uninstall", "--dry-run", "--no-launch"))
BIN = f"{H}/.ping/bin/ping-hook"; APP = f"{H}/Applications/Ping.app"; LABEL = "local.ping.panel"; AGENT = f"{H}/Library/LaunchAgents/{LABEL}.plist"
def h(agent, **k): return {"hooks": [{"type": "command", "command": f'"{BIN}" {agent}', **k}]}
quick, wake = dict(timeout=5), dict(asyncRewake=True, timeout=86400)
CLAUDE = {**{e: h("claude", **quick) for e in ("UserPromptSubmit", "PostToolUse", "PostToolUseFailure", "StopFailure", "SessionEnd")},
          "PermissionRequest": h("claude", timeout=3600), "Stop": h("claude", **wake), "SessionStart": h("claude", **wake)}
CODEX = {**{e: h("codex", **quick) for e in ("SessionStart", "UserPromptSubmit", "PostToolUse", "Stop")},
         **{e: h("codex", timeout=1) for e in ("SessionEnd", "Interrupt")}, "PermissionRequest": h("codex", timeout=3600)}
def merge(path, hooks):
    path = os.path.realpath(path); old = open(path).read() if os.path.exists(path) else None
    if old is None and UN: return
    d = json.loads(old) if old and old.strip() else {}   # si no es JSON válido, se detiene aquí sin tocar nada
    cur = d.get("hooks") or {}
    for ev in list(cur):   # quita solo lo de Ping
        groups = []
        for g in cur[ev]:
            keep = [x for x in g.get("hooks", []) if BIN not in x.get("command", "")]
            if keep or not g.get("hooks"): groups.append({**g, "hooks": keep} if "hooks" in g else g)
        if groups: cur[ev] = groups
        else: del cur[ev]
    if not UN:
        for ev, g in hooks.items(): cur.setdefault(ev, []).append(g)
    if cur: d["hooks"] = cur
    else: d.pop("hooks", None)
    new = json.dumps(d, indent=2, ensure_ascii=False) + "\n"
    if old is not None and json.loads(old or "{}") == d: return print("sin cambios ", path)
    print("cambia      ", path, "->", ", ".join(hooks) if not UN else "sin Ping")
    if DRY: return
    if old is not None: shutil.copy2(path, f"{path}.ping-backup-{time.strftime('%Y%m%d-%H%M%S')}")
    if UN and not d and path.endswith("hooks.json"): return os.remove(path)
    os.makedirs(os.path.dirname(path), exist_ok=True); tmp = path + ".ping-tmp"
    with open(tmp, "w") as f: f.write(new)
    if old is not None: shutil.copymode(path, tmp)
    os.replace(tmp, path)
VSIX, EXT = f"{ROOT}/dist/ping-companion.vsix", "local.ping-companion"
def companion():
    """La extensión de Ping para VS Code, con el propio `code` de la app (no hace falta tenerlo en el PATH)."""
    app = subprocess.run(["osascript", "-e", 'POSIX path of (path to application id "com.microsoft.VSCode")'], capture_output=True, text=True).stdout.strip()
    code = app + "Contents/Resources/app/bin/code"
    if not app or not os.path.exists(code): return print("VS Code      no está: Ping abrirá las sesiones en su terminal")
    def run(*a): return subprocess.run([code, *a], capture_output=True, text=True)
    if UN and EXT not in run("--list-extensions").stdout.split(): return
    print("cambia      ", "VS Code", "->", "sin " + EXT if UN else EXT)
    if DRY: return
    r = run("--uninstall-extension", EXT) if UN else run("--install-extension", VSIX, "--force")
    if r.returncode: print("VS Code      no se ha podido:", (r.stderr or r.stdout).strip()[-300:], "\n             Ping sigue funcionando con enlaces")
def git(*a): return subprocess.run(["git", "-C", ROOT, *a], capture_output=True, text=True).stdout.strip()
def commit(app):
    try:
        with open(f"{app}/Contents/Info.plist", "rb") as f: return plistlib.load(f).get("PingCommit", "")
    except FileNotFoundError: return ""
def guard():
    """Solo se instala lo que está en main de GitHub: así la app instalada nunca sale de una rama, de cambios a medias o de una copia vieja."""
    how = "\nPara actualizar Ping: commit en main y scripts/update.sh. Para ver algo a medias: open -n dist/Ping.app --args --demo"
    if not os.path.exists(f"{ROOT}/.git"):   # un ZIP descargado vale, pero no encima de una versión con commit conocido
        if commit(APP): sys.exit("No se instala: esta carpeta no es un clon de git y ya hay un Ping instalado desde uno." + how)
        return
    git("fetch", "-q", "origin", "main"); main, built = git("rev-parse", "--verify", "-q", "refs/remotes/origin/main"), commit(f"{ROOT}/dist/Ping.app")
    if not main or built != main: sys.exit(f"No se instala: lo compilado ({built[:7] + built[40:] or 'sin commit'}) no es main de GitHub ({main[:7] or 'no se encuentra'})." + how)
LSREG = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
def launchctl(*a): return subprocess.run(["launchctl", *a], capture_output=True, text=True)
def opened():
    """Los Ping abiertos, también a mano. Con argumentos (--demo, --shots) no cuentan: no escuchan a los agentes."""
    out = subprocess.run(["ps", "-xo", "pid=,args="], capture_output=True, text=True).stdout
    return [int(l.split(None, 1)[0]) for l in out.splitlines() if l.rstrip().endswith("/Ping.app/Contents/MacOS/Ping")]
def close():
    """launchd solo cierra el que abrió él; si queda otro, el nuevo se cerraría al verlo y seguiría la versión vieja."""
    launchctl("bootout", f"{me}/{LABEL}")
    for sig in (signal.SIGTERM, signal.SIGKILL):
        for p in opened():
            try: os.kill(p, sig)
            except ProcessLookupError: pass
        end = time.time() + 5
        while opened() and time.time() < end: time.sleep(.1)
        if not opened(): return
    sys.exit("No se ha podido cerrar Ping: ciérralo y repite.")
def running():
    r = launchctl("print", f"{me}/{LABEL}"); return "state = running" in r.stdout
if not UN and not all(map(os.path.exists, (f"{ROOT}/dist/Ping.app", VSIX))): sys.exit("Falta dist/: ejecuta antes scripts/build.sh")
if not UN and not DRY: guard()
me = f"gui/{os.getuid()}"
if UN:   # primero los hooks, luego la app
    merge(f"{H}/.claude/settings.json", CLAUDE); merge(f"{H}/.codex/hooks.json", CODEX)
if not DRY:
    if not NOL: close(); time.sleep(.5)
    if os.path.exists(APP): shutil.rmtree(APP)
    if UN:
        for p in (AGENT, BIN):
            if os.path.exists(p): os.remove(p)
    else:
        for p in (BIN, APP, AGENT): os.makedirs(os.path.dirname(p), exist_ok=True)
        os.chmod(f"{H}/.ping", 0o700)
        shutil.copytree(f"{ROOT}/dist/Ping.app", APP, symlinks=True)
        # Nunca encima del que ya hay: macOS guarda la firma por inodo y mataría cada ejecución, dejando colgados los hooks.
        shutil.copy2(f"{APP}/Contents/Helpers/ping-hook", BIN + ".new"); os.replace(BIN + ".new", BIN)
        # La copia compilada se quita: con dos Ping.app, macOS podría abrir la que no es.
        subprocess.run([LSREG, "-u", f"{ROOT}/dist/Ping.app"], capture_output=True); shutil.rmtree(f"{ROOT}/dist/Ping.app")
        with open(AGENT, "wb") as f: plistlib.dump({"Label": LABEL, "ProgramArguments": [f"{APP}/Contents/MacOS/Ping"], "RunAtLoad": True, "KeepAlive": {"SuccessfulExit": False}, "ProcessType": "Interactive"}, f)
if not UN:
    merge(f"{H}/.claude/settings.json", CLAUDE); merge(f"{H}/.codex/hooks.json", CODEX)
    if not DRY and not NOL:
        r = launchctl("bootstrap", me, AGENT); time.sleep(1)   # si se cierra nada más abrirse, que se note
        print("arranque     " + (r.stderr.strip() if r.returncode else "correcto" if running() else "Ping se ha cerrado al abrirse: ábrelo a mano"))
companion()
print("Simulacro: no se ha cambiado nada." if DRY else "Ping desinstalado." if UN else "Ping instalado.")
