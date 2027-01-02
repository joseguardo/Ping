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

## Sesiones en la nube de Anthropic (2-1-2027, Claude Code 2.1.358)
Con un repo de usar y tirar, sin remoto, con un cambio sin commit, un commit sin subir y un archivo sin seguimiento.
- `claude --cloud "<prompt>"` exige una terminal: sin ella sale con 1 («requires an interactive terminal»). En una pseudoterminal crea la sesión en menos de 5 s, sale con 0 e imprime `View: https://claude.ai/code/session_…` y `Resume with: claude --teleport session_…`.
- Antes puede preguntar dos cosas, con «No» marcado: si confías en la carpeta, y si subes el repo a Anthropic («don't ask again for this repository»). Ping debe enseñar esa terminal y dejar que conteste el usuario.
- `CCR_FORCE_BUNDLE=1`: el archivo modificado y el del commit sin subir llegan con el mismo SHA-256; el cambio sigue sin commit. El archivo sin seguimiento no llega. En local no cambian ni `git status` ni el índice.
- Un prompt de 20 KB llega entero.
- Traspaso: `claude -p --resume <id> --fork-session --no-session-persistence --tools ""` tarda 13 s y recoge la decisión, la opción descartada y el siguiente paso. No cambia la conversación original ni deja otra. El prompt va por stdin: `--tools` se traga el argumento siguiente.
- El traspaso no sabe qué hay en los archivos y avisa de que lo no confirmado no viajará: el prompt final debe decir que sí viaja, y qué se queda.
- Hace falta que la app de Claude en GitHub pueda escribir en el repo. Sin eso, `git push` da 403 y, aunque no se fuerce, se envía el paquete en vez de clonar.
- Con paquete, la sesión llega sin `origin` y tiene que pedir el repo con `add_repo`: se quedó parada ahí las dos veces, una de ellas 20 minutos (parece que espera un permiso). Mal para un portátil cerrado.
- Clonando hay `origin` y se puede subir sin permisos, pero los cambios sin commit se quedan en el Mac sin avisar.
- Aceptar la subida vale para siempre en ese repo: después se envía el paquete sin preguntar ni avisar.
- LO QUE FUNCIONA: rama propia con los cambios (índice temporal con `GIT_INDEX_FILE`, `write-tree`, `commit-tree`), `git push`, worktree en esa rama y `claude --cloud` desde él. La carpeta, el índice y HEAD no cambian. La nube clona, trabaja en la rama y sube sin pedir nada, en menos de un minuto. Arranca en una rama `claude/…`: el prompt debe decirle que se pase a la suya.
- `--teleport` recupera la conversación, también lo escrito fuera del Mac, pero con paquete no cambia de rama. Desde el worktree de la rama, tras `git pull --ff-only`, quedan bien la conversación y los archivos, y no pregunta nada.
- Móvil: con el Mac dormido 8 minutos, la sesión recibió un mensaje del móvil, hizo el commit y lo subió.
- SIN PROBAR: traspaso con la sesión abierta en VS Code, 10 minutos seguidos con el Mac dormido, avisos en el móvil y modo de permisos inicial.
