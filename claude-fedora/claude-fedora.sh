#!/usr/bin/env bash
# claude-fedora: instalador NO oficial de claude desktop para fedora
# no tiene nada que ver con anthropic, solo baja cosas de su repositorio
# oficial y revisa la firma antes de instalar nada
#
# uso: ./claude-fedora.sh ver              revisa si hay version nueva, no instala nada
#      ./claude-fedora.sh instalar         instala o actualiza, hay que cerrar claude antes
#      ./claude-fedora.sh regresar         vuelve a la version que tenias antes
#      ./claude-fedora.sh desinstalar      quita la app, tus chats y tu config no se tocan
#      ./claude-fedora.sh avisar on        te avisa una vez al dia si hay version nueva
#      ./claude-fedora.sh avisar off       quita el aviso
set -euo pipefail

fallo() { echo "error: $*" >&2; exit 1; }

REPO=https://downloads.claude.ai/claude-desktop/apt/stable
# huella de la llave de anthropic, comparala tu mismo con la que sale en
# https://code.claude.com/docs/en/desktop-linux.md
FPR=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE

PREFIX="$HOME/.local"
APP="$PREFIX/lib/claude-desktop"
UNIDADES="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
ESTADO="${XDG_STATE_HOME:-$HOME/.local/state}/claude-fedora"
case "$(uname -m)" in
  x86_64)  ARCH=amd64 ;;
  aarch64) ARCH=arm64 ;;
  *) fallo "arquitectura $(uname -m) no soportada, solo x86_64 y aarch64" ;;
esac

# solo https, y si el internet se traba se rinde en vez de quedarse colgado
bajar() {
  curl -fSL "${3:--s}" --proto '=https' --proto-redir '=https' \
    --connect-timeout 20 --speed-limit 1024 --speed-time 60 \
    -o "$2" "$1" || fallo "no se pudo bajar $1, revisa tu internet"
}
instalada() { cat "$APP/.deb-version" 2>/dev/null || echo ninguna; }
hash_de() { sha256sum "$1" | cut -d' ' -f1; }
es_mas_nueva() { [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | LC_ALL=C sort -V | tail -n1)" = "$2" ]; }
cerrado() { ! pgrep -f "^$APP/claude-desktop" >/dev/null || fallo "cierra claude por completo y vuelve a correrlo"; }

# avisa de todo lo que falta de una vez, con el comando para instalarlo
faltan() {
  local f=() c
  for c in curl gpg gpgv ar tar awk sort sha256sum pgrep; do
    command -v "$c" >/dev/null || f+=("$c")
  done
  [ ${#f[@]} -eq 0 ] || fallo "te faltan: ${f[*]}
  en fedora: sudo dnf install curl gnupg2 binutils tar gawk coreutils procps-ng"
}

# revisa la cadena completa, firma -> indice -> lista de paquetes
# deja VERSION, ARCHIVO, SHA y TAMANO del paquete mas nuevo
buscar() {
  local t=$1
  # llavero temporal donde solo entra la llave con esa huella
  export GNUPGHOME="$t/gpg"
  mkdir -m 700 "$GNUPGHOME"
  bajar "${REPO%/apt/stable}/key.asc" "$t/key.asc"
  gpg -q --batch --import "$t/key.asc" 2>/dev/null
  gpg -q --batch --export "$FPR" > "$t/anthropic.gpg"
  [ -s "$t/anthropic.gpg" ] || fallo "la llave no tiene la huella esperada"

  # 1 el indice tiene que venir firmado por anthropic
  bajar "$REPO/dists/stable/Release" "$t/Release"
  bajar "$REPO/dists/stable/Release.gpg" "$t/Release.gpg"
  gpgv --keyring "$t/anthropic.gpg" --status-fd 3 "$t/Release.gpg" "$t/Release" 3>"$t/estado" 2>/dev/null \
    || fallo "la firma no es valida"
  grep -q '^\[GNUPG:\] GOODSIG ' "$t/estado" || fallo "la llave esta vencida o revocada"

  # 2 y no puede estar vencido, asi no te cuelan uno viejo
  local hasta fin
  hasta=$(sed -n 's/^Valid-Until: //p' "$t/Release")
  [ -n "$hasta" ] || fallo "el indice no trae Valid-Until, no puedo saber si es viejo"
  fin=$(date -d "$hasta" +%s 2>/dev/null) || fallo "no entiendo la fecha de vencimiento: $hasta"
  [ "$fin" -ge "$(date +%s)" ] || fallo "el indice esta vencido ($hasta)"

  # 3 la lista de paquetes tiene que coincidir con el indice firmado
  bajar "$REPO/dists/stable/main/binary-$ARCH/Packages" "$t/Packages"
  local esperado
  esperado=$(awk -v p="main/binary-$ARCH/Packages" '/^SHA256:/{s=1;next} /^[^ ]/{s=0} s && $3==p {print $1}' "$t/Release")
  [ "$esperado" = "$(hash_de "$t/Packages")" ] || fallo "la lista de paquetes no coincide"

  VERSION="" ARCHIVO="" SHA="" TAMANO=""
  # el || true es para que si no hay nada salga el mensaje de abajo y no un silencio
  read -r VERSION ARCHIVO SHA TAMANO < <(awk -v RS= -F'\n' '/(^|\n)Package: claude-desktop(\n|$)/ {
      v=f=s=n=""
      for (i=1;i<=NF;i++) {
        if ($i ~ /^Version: /)  v=substr($i,10)
        if ($i ~ /^Filename: /) f=substr($i,11)
        if ($i ~ /^SHA256: /)   s=substr($i,9)
        if ($i ~ /^Size: /)     n=substr($i,7)
      }
      print v, f, s, n
    }' "$t/Packages" | LC_ALL=C sort -V | tail -n1) || true
  [ -n "$SHA" ] || fallo "no encontre claude-desktop en la lista"
}

# desempaca el .deb en tu carpeta, sin sudo y sin correr los scripts que trae
desempacar() {
  local deb version=$2 t
  deb=$(realpath "$1")
  t=$(dirname "$deb")
  mkdir "$t/deb" "$t/root"
  (cd "$t/deb" && ar x "$deb")
  local datos=("$t"/deb/data.tar.*)
  [ -e "${datos[0]}" ] || fallo "el .deb no trae data.tar"
  case "${datos[0]}" in
    *.zst) command -v zstd >/dev/null || fallo "falta zstd: sudo dnf install zstd" ;;
    *.xz)  command -v xz   >/dev/null || fallo "falta xz: sudo dnf install xz" ;;
  esac
  tar -xf "${datos[0]}" -C "$t/root"
  [ -x "$t/root/usr/lib/claude-desktop/claude-desktop" ] || fallo "el paquete no trae la app donde se esperaba"

  mkdir -p "$PREFIX/lib" "$PREFIX/bin" "$PREFIX/share/applications" "$PREFIX/share/icons"
  # primero se copia a un lado, si algo falla no se rompe lo que ya tienes
  rm -rf "$APP.nuevo"
  cp -a "$t/root/usr/lib/claude-desktop" "$APP.nuevo"
  echo "$version" > "$APP.nuevo/.deb-version"
  # lista de iconos que se copian, para poder quitarlos al desinstalar
  (cd "$t/root/usr/share/icons/hicolor" && find . -type f) > "$APP.nuevo/.iconos"
  # la que tenias no se borra, se guarda para poder regresar
  if [ -d "$APP" ]; then
    rm -rf "$APP.anterior"
    mv "$APP" "$APP.anterior"
  fi
  mv "$APP.nuevo" "$APP"

  cp -a "$t/root/usr/share/icons/hicolor" "$PREFIX/share/icons/"
  sed "s|^Exec=claude-desktop|Exec=$PREFIX/bin/claude-desktop|" \
    "$t/root/usr/share/applications/com.anthropic.Claude.desktop" \
    > "$PREFIX/share/applications/com.anthropic.Claude.desktop"
  # para que los enlaces claude:// del inicio de sesion abran la app
  update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true

  rm -f "$PREFIX/bin/claude-desktop"
  cat > "$PREFIX/bin/claude-desktop" <<EOF
#!/bin/sh
# modo oscuro en gnome
if gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null | grep -q dark; then
  export GTK_THEME=Adwaita:dark
fi
exec "$APP/claude-desktop" "\$@"
EOF
  chmod +x "$PREFIX/bin/claude-desktop"
}

# intercambia la version actual con la guardada, correrlo dos veces te deja como estabas
regresar() {
  [ -d "$APP.anterior" ] || fallo "no hay version anterior guardada"
  [ ! -e "$APP.cambio" ] || fallo "quedo un cambio a medias en $APP.cambio, revisalo"
  cerrado
  [ ! -d "$APP" ] || mv "$APP" "$APP.cambio"
  mv "$APP.anterior" "$APP"
  [ ! -d "$APP.cambio" ] || mv "$APP.cambio" "$APP.anterior"
  echo "listo, ahora tienes claude $(instalada)"
}

# quita lo que puso este script, tus chats y tu config (~/.config/Claude) no se tocan
desinstalar() {
  [ -d "$APP" ] || [ -d "$APP.anterior" ] || fallo "no hay nada instalado en $APP"
  cerrado
  echo "voy a borrar:"
  echo "  $APP (y la version guardada)"
  echo "  $PREFIX/bin/claude-desktop, el lanzador y los iconos"
  echo "tus chats y tu config no se tocan"
  if [ "${1:-}" != --si ]; then
    local r=no
    [ -t 0 ] || fallo "sin terminal, usa: $0 desinstalar --si"
    read -r -p "escribe si para seguir: " r
    [ "$r" = si ] || fallo "cancelado, no borre nada"
  fi

  local f
  if [ -f "$APP/.iconos" ]; then
    while IFS= read -r f; do
      case "$f" in *..*) continue ;; esac
      rm -f "$PREFIX/share/icons/hicolor/$f"
    done < "$APP/.iconos"
  fi
  rm -rf "$APP" "$APP.anterior" "$APP.nuevo" "$APP.cambio" "$ESTADO"
  rm -f "$PREFIX/bin/claude-desktop" "$PREFIX/share/applications/com.anthropic.Claude.desktop"
  update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
  avisar off >/dev/null
  echo "listo, claude desktop desinstalado"
}

# un timer de tu usuario que solo revisa y avisa, nunca instala
avisar() {
  local yo
  case "${1:-}" in
    on)
      command -v notify-send >/dev/null || echo "ojo: sin notify-send no te va a llegar el aviso (sudo dnf install libnotify)"
      yo=$(realpath "$0")
      mkdir -p "$UNIDADES"
      printf '[Unit]\nDescription=Avisa si hay Claude Desktop nuevo\n\n[Service]\nType=oneshot\nExecStart="%s" ver --aviso\n' "$yo" \
        > "$UNIDADES/claude-fedora-aviso.service"
      # espera 5 minutos despues de prender, para que ya haya internet
      printf '[Unit]\nDescription=Revision diaria de Claude Desktop\n\n[Timer]\nOnStartupSec=5min\nOnUnitActiveSec=1d\n\n[Install]\nWantedBy=timers.target\n' \
        > "$UNIDADES/claude-fedora-aviso.timer"
      chmod +x "$yo"
      systemctl --user daemon-reload
      systemctl --user enable --now claude-fedora-aviso.timer
      echo "aviso diario activado, no muevas $yo de lugar" ;;
    off)
      systemctl --user disable --now claude-fedora-aviso.timer 2>/dev/null || true
      rm -f "$UNIDADES/claude-fedora-aviso.service" "$UNIDADES/claude-fedora-aviso.timer"
      systemctl --user daemon-reload 2>/dev/null || true
      echo "aviso diario desactivado" ;;
    *) fallo "usa: $0 avisar on | off" ;;
  esac
}

principal() {
  [ "$(id -u)" -ne 0 ] || fallo "no lo corras con sudo"
  case "${1:-}" in
    ver|instalar) faltan ;;
    regresar) regresar; return ;;
    desinstalar) desinstalar "${2:-}"; return ;;
    avisar) avisar "${2:-}"; return ;;
    *) fallo "usa: $0 ver | instalar | regresar | desinstalar | avisar on/off" ;;
  esac

  # global para que el trap la alcance a borrar al salir
  mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}"
  tmp=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/claude-fedora.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  buscar "$tmp"
  local actual
  actual=$(instalada)
  echo "firma correcta, instalada: $actual, ultima: $VERSION ($((${TAMANO:-0} / 1000000)) mb)"

  if [ "$1" = ver ]; then
    if es_mas_nueva "$actual" "$VERSION"; then
      if [ "${2:-}" = --aviso ]; then
        # un solo aviso por version, no todos los dias lo mismo
        mkdir -p "$ESTADO"
        if [ "$(cat "$ESTADO/avisada" 2>/dev/null || true)" != "$VERSION" ] \
          && notify-send -a Claude "hay claude $VERSION" "cierra claude y corre: bash $(realpath "$0") instalar"; then
          echo "$VERSION" > "$ESTADO/avisada"
        fi
      else
        echo "hay una nueva, cierra claude y corre: $0 instalar"
      fi
    fi
    return 0
  fi

  [ "$actual" != "$VERSION" ] || { echo "ya tienes la ultima"; return 0; }
  # no dejar que te regresen a una version anterior
  [ "$actual" = ninguna ] || es_mas_nueva "$actual" "$VERSION" || fallo "la version ofrecida es mas vieja que la tuya"
  cerrado

  echo "bajando $VERSION"
  bajar "$REPO/$ARCHIVO" "$tmp/claude.deb" --progress-bar
  [ "$(hash_de "$tmp/claude.deb")" = "$SHA" ] || fallo "el paquete no coincide, no instalo nada"
  # otra vez, por si lo abriste mientras bajaba
  cerrado
  desempacar "$tmp/claude.deb" "$VERSION"
  echo "listo, ya tienes claude $VERSION"
}

# si alguien lo carga con source para probarlo, no corre nada
if [ "${BASH_SOURCE[0]}" = "$0" ]; then principal "$@"; fi
