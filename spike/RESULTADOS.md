# Prueba de viabilidad (25-12-2026)

Claude Code 2.1.358 (protocolo de la extensión de VS Code) y 2.1.283 (terminal). Codex 0.180.0-alpha.5.1.

## Claude Code
- `PermissionRequest` y el diálogo nativo aparecen a la vez. Si responde el hook, el nativo se cancela.
- Si se responde en el nativo, el hook NO recibe señal y sigue vivo. Ping debe cerrar la tarjeta con `PostToolUse` o `Stop`, y liberar el hook. El evento no trae `tool_use_id`: emparejar por `tool_name` + `tool_input`.
- `Stop` con `asyncRewake` y salida 2 despierta una sesión inactiva (VS Code emulado y terminal real).
- Los hooks en espera se acumulan, uno por turno, y al cerrar stdin la sesión siguió abierta más de 8 s con ellos vivos (con SIGTERM sale en 0,7 s). Ping debe mantener como mucho uno por sesión.
- `AskUserQuestion`: `updatedInput = {...tool_input, answers: {pregunta: opción}}`.
- `ExitPlanMode`: `updatedInput = tool_input`. Pasa a modo `default`.
- Plan editado: `updatedInput.plan` distinto; Claude recibe «Approved Plan (edited by user)» y sigue la versión editada (`t11.py`).
- Pedir cambios: `deny` con el comentario en `message`; Claude revisa y vuelve a llamar a `ExitPlanMode`.
- Denegar: `{behavior: "deny", message}`. Siempre: `updatedPermissions` con la regla `addRules` sugerida.

## Codex
- `codex queue` despierta en unos 6 s un hilo inactivo cargado en otro app-server.
- Los hooks se cargan en app-server solo si la raíz del repo es de confianza, y quedan `untrusted` hasta aprobarlos.
- `--dangerously-bypass-hook-trust` no los activó en app-server.
- SIN PROBAR: ejecución real de los hooks de Codex y su `PermissionRequest`. Requiere que el usuario los apruebe.

Ojo: `thread/start` con `workspace-write` añade el proyecto como de confianza en `~/.codex/config.toml`.

## Extensión compañera de VS Code (`spike/vscode/`, extensión de Claude 2.1.358, VS Code 1.115)
- `claude-vscode.editor.open()` desde otra extensión abre una pestaña en 50 ms, sin diálogo y con el cursor en el campo de texto.
- `editor.open(undefined, prompt)` deja el prompt escrito. Enviarlo solo puede hacerlo la extensión de Claude: hay que pulsar Intro.
- `editor.open(id)` con la sesión ya abierta trae su pestaña, y `editor.action.clipboardPasteAction` pega en ella y no en otra.
- El registro `~/.claude/sessions` pasa a `waiting` (con `waitingFor`) al abrir un diálogo y a `busy` al contestarlo, en unos 50 ms. También en VS Code.
