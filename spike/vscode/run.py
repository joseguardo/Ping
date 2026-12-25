#!/usr/bin/env python3
"""Abre un VS Code aparte (perfil propio, carpeta temporal), prueba extension.js y lo cierra. Usa el portapapeles y lo devuelve."""
import json, os, shutil, socket, subprocess, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__)); T = os.path.realpath(tempfile.mkdtemp(prefix="pingvs", dir="/tmp"))
app = subprocess.run(["osascript", "-e", 'POSIX path of (path to application id "com.microsoft.VSCode")'], capture_output=True, text=True).stdout.strip()
W, U = T + "/prueba", T + "/perfil"; os.makedirs(W); os.makedirs(U + "/User")
json.dump({"security.workspace.trust.enabled": False, "workbench.startupEditor": "none", "claudeCode.preferredLocation": "panel", "claudeCode.initialPermissionMode": "plan", "claudeCode.newLook": True, "telemetry.telemetryLevel": "off", "update.mode": "none"}, open(U + "/User/settings.json", "w"))
s = socket.socket(); s.bind(("127.0.0.1", 0)); PORT = str(s.getsockname()[1]); s.close()
p = subprocess.Popen([app + "Contents/MacOS/" + os.listdir(app + "Contents/MacOS")[0], "--user-data-dir", U, "--extensionDevelopmentPath=" + HERE, "--remote-debugging-port=" + PORT, "--new-window", W], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env={**{k: v for k, v in os.environ.items() if not k.startswith(("ELECTRON_", "VSCODE_", "CLAUDE"))}, "PING_SPIKE_PORT": PORT})
try:
    for _ in range(55):
        time.sleep(1)
        try: r = json.load(open(W + "/resultado.json"))
        except Exception: continue
        if r.get("done"): break
    else: print("sin terminar")
    print(open(W + "/resultado.json").read() if os.path.exists(W + "/resultado.json") else "sin resultado")
finally: p.terminate(); p.wait(10); time.sleep(1); shutil.rmtree(T, ignore_errors=True)
