"""Hook de prueba: registra cada evento y espera respuesta en ctl/."""
import json, os, signal, sys, time
D = os.path.dirname(os.path.abspath(__file__)); RUN = os.environ.get("SPIKE_RUN", "x")
def log(**k):
    with open(f"{D}/log-{RUN}.jsonl", "a") as f: f.write(json.dumps({"t": time.time(), "pid": os.getpid(), **k}) + "\n")
def wait(name, secs):
    p = f"{D}/ctl/{RUN}-{name}"; end = time.time() + secs
    while time.time() < end:
        if os.path.exists(p):
            s = open(p).read(); os.rename(p, p + ".used"); return s
        time.sleep(.05)
for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
    signal.signal(s, lambda n, _: (log(killed=n), os._exit(0)))
mode = sys.argv[1]; d = json.load(sys.stdin); log(mode=mode, ev=d)
if mode == "perm":
    r = wait("perm", 60); log(answered=r)
    if r: print(r)
elif mode == "rewake":
    r = wait("prompt", 90); log(rewake=r)
    if r: print(r, file=sys.stderr); sys.exit(2)
