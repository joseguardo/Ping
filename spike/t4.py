import pty, re, select, struct, fcntl, termios
from claude_drive import *
R = f"tty-{int(time.time())}"; env = {k: v for k, v in os.environ.items() if not k.startswith(("CLAUDE", "AI_AGENT"))}; env.update(SPIKE_RUN=R, TERM="xterm-256color")
pid, fd = pty.fork()
if pid == 0:
    os.chdir(W); os.execve(os.path.expanduser("~/.local/bin/claude"), ["claude", "--model", "claude-haiku-5-5", "--setting-sources", "project", "--permission-mode", "default"], env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0)); buf = ""
def pump(s, f=None):
    global buf
    end = time.time() + s
    while time.time() < end:
        if select.select([fd], [], [], .1)[0]:
            try: buf += os.read(fd, 65536).decode("utf8", "ignore")
            except OSError: return
        if f and f(): return True
def txt(): return re.sub(r"\s+", " ", re.sub(r"\x1b\][^\x07]*\x07|\x1b\[[0-9;?<>=]*[a-zA-Z]|\x1b.", " ", buf))
class X: run = R; ctl = C.ctl
ev = lambda n: [r for r in log(R) if r.get("ev", {}).get("hook_event_name") == n]
try:
    pump(6); print("START", txt()[-500:])
    if "trust" in txt().lower() and not ev("SessionStart"): print("TRUST DIALOG shown"); os.write(fd, b"\r"); pump(5)
    buf = ""; os.write(b"" and 0 or fd, b"Run exactly this bash command and nothing else: touch probe_tty.txt"); pump(1); os.write(fd, b"\r")
    print("hook", bool(pump(35, lambda: ev("PermissionRequest")))); pump(2.5); print("SCREEN while pending:", txt()[-600:])
    buf = ""; X().ctl("perm", decision(behavior="allow")); print("stopped", bool(pump(25, lambda: ev("Stop"))), "file", os.path.exists(W + "/probe_tty.txt")); pump(3)
    buf = ""; X().ctl("prompt", "The user sent this message from the Ping panel: reply with only the word PINGPONG"); print("woke", bool(pump(20, lambda: len(ev("Stop")) > 1))); pump(1)
    print("last msg:", [e["ev"].get("last_assistant_message") for e in ev("Stop")]); print("SCREEN:", txt()[-400:])
finally: os.kill(pid, 15)
