import pty, re, select, struct, fcntl, termios
src = open("t4.py").read().split("try:\n    pump(6)")[0]
CXB = "sorted(glob.glob(os.path.expanduser('~/.vscode/extensions/openai.chatgpt-*/bin/macos-aarch64/codex')))[-1]"
a = src.index("os.execve("); b = src.index("\n", a)
src = src[:a] + f"os.execve({CXB}, ['codex', '--dangerously-bypass-hook-trust', '-c', 'projects.\"' + os.path.dirname(os.path.dirname(D)) + '\".trust_level=\"trusted\"', '-c', 'model_reasoning_effort=\"low\"', '-a', 'on-request', '-s', 'read-only'], env)" + src[b:]
src = src.replace('"tty-', '"ctui-').replace('f"tty', 'f"ctui'); exec(src)
try:
    pump(6); print("START", txt()[-500:]); buf = ""
    os.write(fd, b"Run this shell command, requesting escalated permissions because the sandbox is read-only: touch probe_ctui.txt"); pump(1); os.write(fd, b"\r")
    print("perm hook", bool(pump(25, lambda: ev("PermissionRequest")))); pump(2); print("SCREEN pending:", txt()[-500:])
    X().ctl("perm", decision(behavior="allow")); print("stop", bool(pump(15, lambda: ev("Stop"))), "file", os.path.exists(W + "/probe_ctui.txt"))
    for r in log(R):
        if "ev" in r: print(r["ev"].get("hook_event_name"), json.dumps(r["ev"])[:420])
finally: os.kill(pid, 15)
