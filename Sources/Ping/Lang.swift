import Foundation

/// Idioma de la interfaz. No afecta a lo que reciben los agentes.
enum Lang: String, CaseIterable { case es, en
    static let testing = ProcessInfo.processInfo.environment["PING_TEST"] == "1"   // las pruebas comparan textos en español
    static var now = testing ? .es : UserDefaults.standard.string(forKey: "lang").flatMap(Lang.init) ?? system
    static var system: Lang { Locale.preferredLanguages.first?.hasPrefix("es") == true ? .es : .en }
    var name: String { self == .es ? "Español" : "English" }
}
/// Texto en el idioma elegido. La clave es el texto en español; cada `%@` se cambia por un argumento, en orden.
func T(_ es: String, _ args: Any...) -> String {
    let p = (Lang.now == .en ? english[es] ?? es : es).components(separatedBy: "%@")
    return p.dropFirst().enumerated().reduce(p[0]) { $0 + ($1.offset < args.count ? "\(args[$1.offset])" : "") + $1.element }
}
/// scripts/test.py comprueba que no falta ninguna y que coinciden los `%@`.
private let english: [String: String] = [
    // Configuración
    "Configuración": "Settings",
    "Idioma": "Language",
    "Atajo para minimizar o abrir Ping": "Shortcut to minimise or open Ping", "Atajo para minimizar o abrir: %@": "Shortcut to minimise or open: %@",
    "Pulsa las teclas, o Esc para cancelar": "Press the keys, or Esc to cancel", "Sin atajo": "No shortcut", "Cambiar el atajo": "Change the shortcut", "quitar": "remove",
    "Usa ⌃ o ⌘ junto a otra tecla modificadora, o una tecla F": "Use ⌃ or ⌘ with another modifier key, or an F key",
    "macOS no deja usar %@: elige otro atajo": "macOS won't allow %@: choose another shortcut",
    "Ping ya usa %@ para otra cosa: elige otro atajo": "Ping already uses %@ for something else: choose another shortcut",
    "Dictar: pulsa el atajo, o mantenlo mientras hablas": "Dictate: press the shortcut, or hold it while you speak",
    "Automático": "Automatic", "En automático, Ping reconoce si cada dictado es en español o en inglés": "In automatic, Ping detects whether each dictation is in Spanish or English",
    "Enviar a los 3 segundos de parar": "Send 3 seconds after stopping", "Solo a sesiones abiertas. Se cancela con Esc, un clic, el atajo o al escribir": "Only to open sessions. Cancel with Esc, a click, the shortcut or by typing",
    "Sonido cuando te necesitan": "Sound when you're needed",
    // Dictado
    "Dictar": "Dictate", "Parar el dictado": "Stop dictating",
    "Escuchando… Esc para parar": "Listening… Esc to stop", "Transcribiendo…": "Transcribing…", "Se envía en %@… Esc para cancelar": "Sending in %@… Esc to cancel",
    "macOS te pide permiso para dictar": "macOS is asking for permission to dictate", "Permiso concedido: ya puedes dictar": "Permission granted: you can dictate now",
    "Activa Ping en Ajustes del Sistema › Privacidad y seguridad › Micrófono": "Turn on Ping in System Settings › Privacy & Security › Microphone",
    "Activa Ping en Ajustes del Sistema › Privacidad y seguridad › Reconocimiento de voz": "Turn on Ping in System Settings › Privacy & Security › Speech Recognition",
    "Falta el dictado en %@: descárgalo en Ajustes del Sistema › Teclado › Dictado": "Dictation in %@ is missing: download it in System Settings › Keyboard › Dictation",
    "Para dictar, abre Ping como app": "To dictate, open Ping as an app", "No se ha podido usar el micrófono": "Couldn't use the microphone",
    "Ninguno": "None",
    "Colores del modo oscuro": "Dark mode colours", "Colores del modo claro": "Light mode colours",
    "Fondo": "Background", "Acento": "Accent", "Elegir otro color": "Choose another colour", "restablecer": "reset",
    "Ácido": "Acid", "Ámbar": "Amber", "Hielo": "Ice", "Coral": "Coral", "Violeta": "Violet", "Cielo": "Sky", "Bosque": "Forest",
    "Elegir archivo…": "Choose file…",
    "cambiar": "change",
    "Usar": "Use",
    "Elige un sonido: MP3, WAV, M4A, AIFF…": "Choose a sound: MP3, WAV, M4A, AIFF…",
    "No se puede usar «%@»: macOS no lo reproduce o no se pudo copiar": "Can't use “%@”: macOS can't play it, or it couldn't be copied",
    // Estados
    "te espera": "needs you", "error": "error", "terminado": "finished", "trabajando": "working", "en reposo": "idle",
    "FIN": "END", "ERR": "ERR",
    "Ping: %@ trabajando, %@ te esperan, %@ terminados": "Ping: %@ working, %@ waiting for you, %@ finished",
    "Sesiones que te esperan: %@": "Sessions waiting for you: %@",
    "sin carpeta": "no folder",
    "principal": "primary",
    // Menú y panel
    "Poner en horizontal": "Switch to horizontal", "Poner en vertical": "Switch to vertical",
    "Modo oscuro": "Dark mode", "Modo claro": "Light mode",
    "Estados de la demo": "Demo states",
    "Salir de Ping": "Quit Ping",
    "Salir de Ping: deja de escuchar a los agentes": "Quit Ping: stop listening to agents",
    "Nueva sesión en otra carpeta": "New session in another folder",
    "Nueva sesión en %@": "New session in %@",
    "Terminal en %@": "Terminal in %@",
    "cerrar": "close", "volver": "back", "ir allí": "go there", "ocultar": "hide",
    "Ningún agente abierto": "No agents open",
    // Terminar una sesión
    "¿Terminar?": "End it?", "Terminando…": "Ending…",
    "Terminar «%@». Se retoma con claude --resume": "End “%@”. Resume it with claude --resume",
    "No se ha podido terminar: hazlo en su ventana": "Couldn't end it: do it in its own window",
    // Aprobar todo
    "¿Seguro? Pulsa otra vez": "Sure? Click again",
    "Sin restricciones": "Unrestricted",
    "Aprobar todo": "Approve all",
    "Aprueba todo": "Approves everything",
    "Ping aprueba todo": "Ping approves everything",
    "Claude está en modo sin restricciones: se cambia en la propia sesión": "Claude is in unrestricted mode: change it in the session itself",
    "Ping permite todo lo que pida esta sesión, sin preguntarte. Las preguntas y los planes te siguen llegando": "Ping allows everything this session asks for, without asking you. You still get questions and plans",
    // Sesión nueva
    "Nueva sesión": "New session",
    "agente": "agent", "carpeta": "folder", "repo": "repo", "estado": "status", "sesión": "session",
    "Abriendo VS Code…": "Opening VS Code…",
    "Con ⌥: escribir el prompt aquí o elegir el modo": "With ⌥: write the prompt here or choose the mode",
    "Primer prompt": "First prompt",
    "En una terminal de Ping": "In a Ping terminal",
    "En una terminal de Ping: VS Code no deja elegir el modo desde fuera": "In a Ping terminal: VS Code doesn't let other apps choose the mode",
    "En VS Code: el prompt queda escrito, pulsa Intro allí": "In VS Code: the prompt is filled in, press Return there",
    "Modo plan": "Plan mode",
    "Claude propone un plan y espera a que lo apruebes": "Claude proposes a plan and waits for your approval",
    "Claude no pide permiso para nada. La primera vez te pide aceptarlo en la terminal": "Claude never asks for permission. The first time, it asks you to accept this in the terminal",
    "Reintentar": "Retry", "Abrir sin prompt": "Open without a prompt",
    "Esa carpeta no existe": "That folder doesn't exist",
    "No veo la sesión nueva en VS Code. Si te pide permiso para abrir el enlace, acéptalo allí.": "I can't see the new session in VS Code. If it asks for permission to open the link, accept it there.",
    "VS Code no ha abierto Claude en esta carpeta. Si te pregunta si confías en ella, acepta y reintenta.": "VS Code hasn't opened Claude in this folder. If it asks whether you trust it, accept and retry.",
    // Sesión
    "Tamaño automático": "Automatic size",
    "Reducir la lectura": "Shrink reading area", "Ampliar la lectura": "Enlarge reading area",
    "Escribe un prompt": "Write a prompt",
    "Adjuntar archivo": "Attach file",
    "Capturar pantalla: arrastra para elegir la zona, o pulsa Espacio para una ventana": "Capture screen: drag to select an area, or press Space for a window",
    "Falta el permiso de grabación de pantalla": "Screen recording permission is missing",
    "Aún no hay mensajes.": "No messages yet.",
    "… *Recortado: ve allí para leerlo entero.*": "… *Truncated: go there to read it all.*",
    "Rama: %@": "Branch: %@",
    // Tarjeta
    "Permiso": "Approval", "Pregunta": "Question", "Plan": "Plan",
    "Recortado: ve allí para leerlo entero": "Truncated: go there to read it all",
    "Hay más: desplaza para verlo todo": "There's more: scroll to see it all",
    "Texto del plan": "Plan text",
    "Minimizar sin responder": "Minimize without answering",
    "Pregunta anterior": "Previous question", "Pregunta siguiente": "Next question",
    "Enviar": "Send", "Otra respuesta": "Another answer", "Otra": "Other",
    "Aprobar mi versión": "Approve my version", "Descartar cambios": "Discard changes",
    "Qué hay que cambiar": "What should change", "Cancelar": "Cancel",
    "Editar": "Edit", "Pedir cambios": "Ask for changes",
    "Aprobar": "Approve", "Permitir": "Allow", "Rechazar": "Reject", "Denegar": "Deny",
    "Siempre": "Always", "Permitir siempre: %@": "Always allow: %@", "Ir allí": "Go there",
    // Avisos
    "Sin enviar: escribe algo en la sesión y saldrá después": "Not sent: write something in the session and it will go out afterwards",
    "Enviado como aviso automático: para aprobar algo, escríbelo en su terminal": "Sent as an automatic notice: to approve something, type it in its terminal",
    "En cola: se enviará al terminar": "Queued: it will be sent when it finishes",
    "Sin enviar: Claude no está listo en su terminal. «%@»": "Not sent: Claude isn't ready in its terminal. “%@”",
    "Tú: %@": "You: %@",
    "Escrito, pero Claude no lo ha confirmado: míralo en su terminal": "Typed, but Claude hasn't confirmed it: check its terminal",
    "Enviando a Codex…": "Sending to Codex…",
    "En cola en Codex": "Queued in Codex",
    "Codex no aceptó el mensaje: «%@»": "Codex didn't accept the message: “%@”",
    "Esta sesión aún no está conectada a Ping. Escribe en ella una vez.": "This session isn't connected to Ping yet. Write in it once.",
    "Pegado en VS Code: pulsa Intro allí": "Pasted in VS Code: press Return there",
    "Copiado: pégalo en VS Code con ⌘V y pulsa Intro": "Copied: paste it in VS Code with ⌘V and press Return",
    // Terminales
    "La carpeta %@ no existe. Esta terminal está en tu carpeta personal.": "The folder %@ doesn't exist. This terminal is in your home folder.",
    "Hay un comando en marcha en esta terminal.": "A command is running in this terminal.",
    "Cerrar terminal": "Close terminal",
    "Hay 1 terminal ejecutando algo. Al salir se interrumpe.": "1 terminal is running something. Quitting will interrupt it.",
    "Hay %@ terminales ejecutando algo. Al salir se interrumpe.": "%@ terminals are running something. Quitting will interrupt them.",
    "Otra terminal": "Another terminal",
    "Sigue abierta por detrás": "Stays open in the background",
    "Termina esta terminal": "Ends this terminal",
    "abrir terminal": "open terminal", "mostrar terminal": "show terminal",
    // Archivos
    "Adjuntar": "Attach", "Elige lo que quieres enviar al agente": "Choose what to send to the agent",
    "Elegir": "Choose", "Carpeta de la nueva sesión": "Folder for the new session",
    "Quitar": "Remove", "Quitar %@": "Remove %@",
    // Aplicación
    "Ping ya está abierto.": "Ping is already open.",
    "Edición": "Edit", "Cortar": "Cut", "Copiar": "Copy", "Pegar": "Paste", "Seleccionar todo": "Select all",
]
