#!/bin/bash
# Publica main en GitHub y actualiza el Ping instalado, el que abre el Launchpad. Es la única forma de actualizarlo.
# Compila el último commit en una copia aparte (.build/main): lo que esté a medias en la carpeta ni entra ni estorba.
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "No se ha actualizado: $*" >&2; exit 1; }
mkdir -p .build
# Una actualización a la vez. El cerrojo se suelta solo, también si esto se interrumpe.
if [ -z "${PING_LOCK:-}" ]; then PING_LOCK=1 exec lockf -k -t 300 .build/update.lock "$PWD/scripts/update.sh" "$@"; fi
[ "$(git branch --show-current)" = main ] || fail "estás en «$(git branch --show-current)». Lleva los commits a main y repite."
git fetch -q origin main || fail "no se puede leer GitHub."
git merge-base --is-ancestor origin/main HEAD || fail "GitHub tiene commits que aquí faltan. Ejecuta: git pull --rebase --autostash"
C=$(git rev-parse HEAD); W=.build/main
git worktree prune
if [ -e "$W/.git" ]; then git -C "$W" checkout -q --force --detach "$C"; else git worktree add -q --detach "$W" "$C"; fi
# Si no compila, se para aquí: ni se publica ni se instala. A veces el compilador de Swift se queda colgado: a los 3 minutos se corta y se repite una vez.
python3 - "$W/scripts/build.sh" <<'P' || fail "no compila."
import os, signal, subprocess, sys
for _ in range(2):
    p = subprocess.Popen(sys.argv[1:], start_new_session=True)
    try: sys.exit(p.wait(180))
    except subprocess.TimeoutExpired: print("El compilador se ha colgado.", flush=True)
    finally:
        try: os.killpg(p.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError): pass
sys.exit(1)
P
git push -q origin "$C:refs/heads/main" || fail "GitHub no ha aceptado los commits."
"$W/scripts/install.py" "$@"
echo "Ping actualizado: $(git log -1 --format='%h %s' "$C")"
if [ -n "$(git status --porcelain)" ]; then echo "Sin commit, así que no están incluidos:"; git status --short; fi
