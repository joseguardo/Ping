# Ping

[English](README.md)

Panel flotante para macOS que avisa cuando tus agentes (Claude Code y Codex) terminan o te necesitan, y deja responderles sin cambiar de ventana.

    scripts/build.sh                  # compila dist/Ping.app
    open dist/Ping.app --args --demo  # demo con datos falsos
    swift build && scripts/test.py && scripts/test_vscode.py    # pruebas, aisladas de tu configuración
    swift build -c release && scripts/stress.py    # estrés: 300 sesiones, 60 terminales, avisos cruzados, Ping colgado o reiniciado
    scripts/install.py --dry-run      # qué cambiaría al instalar
    scripts/install.py                # instala y conecta los hooks
    scripts/install.py --uninstall    # quita solo lo que añadió Ping
    scripts/update.sh                 # publica main en GitHub y actualiza la app instalada (si puedes escribir en el repositorio)

Clic: abrir. Arrastrar: mover (junto a un borde cambia de orientación). Arrastrar un borde o una esquina del panel, o una esquina de la pastilla: cambiar el tamaño; se guarda uno para vertical, otro para horizontal y otro para la pastilla, y «Tamaño automático», en el clic derecho, lo quita. Clic derecho: opciones y salir. «Ocultar» encoge el panel; el botón de encendido, junto a la tuerca, cierra Ping: deja de escuchar a los agentes hasta que abras `~/Applications/Ping.app` o vuelvas a iniciar sesión en el Mac. El sol o la luna, junto a «ir allí», cambia entre claro y oscuro.

La tuerca del panel inicial abre la configuración: idioma de Ping (español o inglés, por defecto el del sistema; no cambia el de los agentes), sus dos colores y sonido del aviso: uno de macOS, un archivo tuyo (MP3, WAV, M4A, AIFF…) o ninguno. Del archivo se guarda una copia en `~/.ping/sound` y suenan 5 segundos como mucho. Los textos en inglés están en `Lang.swift`.

Los dos colores son el fondo y el acento: hay combinaciones listas y puedes elegir cualquier otra. El modo oscuro y el claro guardan cada uno la suya. Ping calcula los demás tonos (`Theme.swift`) y corrige los que no se leerían.

Cuando una sesión termina y Ping está minimizado, su hilo se abre solo, sin coger el teclado. «Volver» lo cierra y deja la pastilla. Si ya tienes algo abierto no lo cambia: la sesión queda en FIN. Un permiso pasa por delante, salvo que estés escribiendo.

⌃⌥P minimiza o abre Ping desde cualquier app, sin perder lo que tengas a medio escribir. Tras minimizarlo así, solo lo abren los permisos, preguntas y planes: las sesiones que terminan se quedan en FIN. El atajo se cambia o se quita en la configuración.

⌃⌥D dicta desde cualquier app: un toque empieza y otro para, o se mantiene pulsado mientras hablas. El texto va al campo que haya en pantalla o, si no hay, a la última sesión que cambió y no espera un permiso; se queda ahí hasta que pulses Intro. Dictar nunca contesta un permiso. En la configuración se puede activar que se envíe solo a los 3 segundos de parar (solo a sesiones abiertas; lo cancelan Esc, un clic, el atajo o escribir) y elegir el idioma. En automático, cada dictado se reconoce entero en español o en inglés: si mezclas los dos en una frase, puede fallar. El audio se transcribe en el Mac y no se guarda. La primera vez macOS pide permiso para el micrófono y el reconocimiento de voz; el dictado para solo a los 5 minutos.

Dentro de una sesión: el clip adjunta archivos (también se pueden arrastrar), la cámara captura la pantalla y `>_` abre una terminal en la misma carpeta que la sesión. Las terminales siguen vivas al ocultarlas, no al salir de Ping.

Planes de Claude: aprobar, editar el texto y aprobar tu versión, o pedir cambios con un comentario. `+` en un proyecto abre una sesión nueva de Claude en VS Code, con el cursor listo para escribir; el `+` general deja elegir carpeta. Con ⌥ sale el formulario, para escribir el prompt en Ping (allí queda a falta de Intro), adjuntar archivos o elegir el modo. VS Code no deja elegirlo desde fuera: si no es el que usa de serie (`claudeCode.initialPermissionMode`), o si no hay VS Code, se abre en una terminal de Ping: esas sesiones se cierran al salir de Ping y se retoman con `claude --resume`. Las flechas en diagonal amplían la zona de lectura. Si la sesión de VS Code no aparece en 30 s, Ping avisa.

Mensajes a una sesión de Claude: tienen que entrar por donde escribes tú. Lo que llega por un hook, Claude lo recibe como aviso automático y no lo acepta como aprobación.
- En una terminal de Ping: lo escribe en ella y pulsa Intro. Si Claude está ocupado o esperando un permiso, sale al terminar.
- En VS Code: abre la sesión y lo pega; tú pulsas Intro. Sustituye lo que tuvieras copiado. Si no puede pegarlo, lo avisa y lo haces tú con ⌘V.
- En otra terminal: sigue yendo por el hook, y Ping lo avisa.

La `×` de cada sesión de Claude en la lista la termina (pide un segundo clic): se cierra su proceso y, si en 5 s no ha salido, se fuerza. La conversación queda guardada y se retoma con `claude --resume`. Codex no la tiene: varias sesiones comparten un mismo proceso.

El icono de la nube, junto al campo de texto de una sesión de Claude que no esté trabajando, la continúa en la nube de Anthropic: sigue con el Mac cerrado y se ve en la app de Claude del móvil. Ping enseña antes qué se envía, lo sube a una rama nueva `ping/…` y tu carpeta no cambia. Claude recibe un resumen de la conversación, no la conversación entera. «traer» descarga la rama en `~/.ping/cloud` y abre allí la conversación. Hace falta que «origin» esté en GitHub y que la [app de Claude](https://github.com/apps/claude) pueda escribir en el repositorio. Si es público, cualquiera puede ver la rama.

«Aprobar todo» (en la tarjeta de permiso o dentro de la sesión; pide un segundo clic) permite sin preguntar lo que pida esa sesión, de Claude o de Codex. Las preguntas y los planes siguen llegando, y las reglas `deny` siguen mandando. Se apaga con un clic, al cerrar la sesión o al salir de Ping. En una sesión nueva, «Sin restricciones» abre Claude con `--permission-mode bypassPermissions`. Un cuadrado de color marca las sesiones que no preguntan.

Cada sesión muestra su worktree y su rama («principal» si es la copia normal del repositorio), también si cambia a mitad de sesión. Los worktrees se agrupan con su repositorio.

## Cómo funciona
Los hooks llaman a `ping-hook`, que habla con la app por `~/.ping/ping.sock`. Si Ping está cerrado, sale sin decir nada y el agente pregunta donde siempre. Ping no aprueba nada por su cuenta, salvo en las sesiones donde actives «Aprobar todo».

- `Sources/PingCore`: protocolo y respuestas en el formato de cada agente.
- `Sources/ping-hook`: lo que ejecutan los hooks.
- `vscode`: la extensión compañera. Une cada ventana de VS Code con Ping por el mismo socket para abrir sesiones y pegar mensajes sin diálogos; sin ella, Ping usa los enlaces de la extensión de Claude. Usa órdenes de esa extensión que no están documentadas.
- Si contestas un permiso en VS Code, Ping lo ve en el registro de sesiones de Claude (`~/.claude/sessions`) y cierra su tarjeta en un segundo.
- `Sources/Ping`: la app. `Store` lleva el estado, `Views` la interfaz, `PingPanel` la ventana.
- Terminal: [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) 1.21.0 (MIT).
- Las capturas se guardan en `~/.ping/files` y se borran a los 7 días. Al agente se le pasa la ruta.
- Icono: `AppIcon.swift` lo dibuja y lo cambia con el modo claro u oscuro del sistema (no con el del panel). Con Ping cerrado se queda el último.
- Para colaborar: [CONTRIBUTING.md](CONTRIBUTING.md) (en inglés). Licencia: [MIT](LICENSE).
- `prototypes/`: referencia visual. `spike/`: prueba de viabilidad y resultados.

Codex exige aprobar los hooks una vez con `/hooks`.
