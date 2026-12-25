// Imprime, por cada chat de Claude abierto, qué tiene el foco y qué hay escrito.
const port = process.argv[2];
const expr = `(() => { const w = document.querySelector("iframe")?.contentWindow ?? window, d = w.document, a = d.activeElement;
  return { visible: d.visibilityState, focus: d.hasFocus(), active: a && [a.tagName, a.getAttribute("role"), a.isContentEditable, a.getAttribute("aria-label")].join("|"),
    inputs: [...d.querySelectorAll('textarea,[contenteditable]:not([contenteditable="false"])')].map((e) => e.value ?? e.innerText), body: d.body.innerText.slice(0, 160) }; })()`;
(async () => {
  const l = (await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).filter((t) => t.url.startsWith("vscode-webview://") && /anthropic/i.test(t.url));
  const out = await Promise.all(l.map((t) => new Promise((r) => { const w = new WebSocket(t.webSocketDebuggerUrl);
    w.onopen = () => w.send(JSON.stringify({ id: 1, method: "Runtime.evaluate", params: { expression: expr, returnByValue: true } }));
    w.onmessage = (m) => { const j = JSON.parse(m.data); if (j.id === 1) { w.close(); r(j.result?.result?.value ?? j.result); } }; w.onerror = () => r("error"); })));
  console.log(JSON.stringify(out)); process.exit(0);
})();
