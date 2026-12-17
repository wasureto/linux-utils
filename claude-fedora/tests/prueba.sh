#!/usr/bin/env bash
# pruebas de claude-fedora.sh
# todo en local: llave de mentira, servidor falso y .deb falso
# no usa internet y no toca tu instalacion de claude
# las variables (REPO, FPR, ARCH...) las usa el script que se carga con source
# shellcheck disable=SC2034,SC2317,SC2329
set -uo pipefail
export LC_ALL=C

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S="$AQUI/../claude-fedora.sh"
W=$(mktemp -d)
bien=0
mal=0

limpiar() {
  local h
  # gpg deja agentes vivos un rato, los cierro por las buenas
  for h in "$W"/kg "$W"/kg2 "$W"/x.*/gpg; do
    [ -d "$h" ] && gpgconf --homedir "$h" --kill all 2>/dev/null
  done
  rm -rf "$W"
}
trap limpiar EXIT

ok() { bien=$((bien + 1)); echo "  ok     $1"; }
no() { mal=$((mal + 1)); echo "  FALLA  $1"; }
# descripcion, codigo esperado, texto esperado, salida, codigo real
espero() {
  if [ "$5" = "$2" ] && { [ -z "$3" ] || grep -qF -- "$3" <<<"$4"; }; then
    ok "$1"
  else
    no "$1 (codigo $5, salida: $4)"
  fi
}

echo "== sintaxis"
if bash -n "$S"; then ok "bash -n"; else no "bash -n"; fi

echo "== es_mas_nueva"
nueva() { # actual, ofrecida, esperado
  local r=no
  # shellcheck source=/dev/null
  r=$( (source "$S"; if es_mas_nueva "$1" "$2"; then echo si; else echo no; fi) )
  espero "$1 -> $2" 0 "$3" "$r" 0
}
nueva 1.2.3 1.2.4 si
nueva 1.2.4 1.2.3 no
nueva 1.2.3 1.2.3 no
nueva 1.9.0 1.10.0 si
nueva 1.2.3-1 1.2.3-2 si
nueva 1.2.3~rc1 1.2.3 si
nueva 1.2.3 1.2.3~rc1 no
nueva ninguna 1.2.3 no

echo "== llaves de mentira"
nueva_llave() { # carpeta
  mkdir -m 700 "$1"
  GNUPGHOME=$1 gpg -q --batch --passphrase '' --quick-generate-key "prueba <p@p>" ed25519 sign never 2>/dev/null
  GNUPGHOME=$1 gpg --batch --with-colons --list-keys 2>/dev/null | awk -F: '/^fpr/{print $10; exit}'
}
FP=$(nueva_llave "$W/kg")
FP2=$(nueva_llave "$W/kg2")
[ -n "$FP" ] && [ -n "$FP2" ] || { echo "no pude crear las llaves de prueba"; exit 1; }

# carpeta, Valid-Until (vacio = sin campo), contenido de Packages
armar() {
  local d=$1/apt/stable/dists/stable
  mkdir -p "$d/main/binary-amd64"
  GNUPGHOME=$W/kg gpg -q --batch --armor --export "$FP" > "$1/key.asc"
  printf '%b' "$3" > "$d/main/binary-amd64/Packages"
  {
    echo "Origin: prueba"
    echo "Suite: stable"
    [ -n "$2" ] && echo "Valid-Until: $2"
    echo "SHA256:"
    echo " $(sha256sum "$d/main/binary-amd64/Packages" | cut -d' ' -f1) $(stat -c %s "$d/main/binary-amd64/Packages") main/binary-amd64/Packages"
  } > "$d/Release"
  GNUPGHOME=${FIRMA:-$W/kg} gpg -q --batch --detach-sign -o "$d/Release.gpg" "$d/Release"
}

PKG='Package: claude-desktop\nVersion: 1.0.0\nFilename: pool/a.deb\nSHA256: aaa\nSize: 111\n\nPackage: claude-desktop\nVersion: 1.10.0\nFilename: pool/b.deb\nSHA256: bbb\nSize: 222\n\nPackage: otro\nVersion: 9\nFilename: pool/c.deb\nSHA256: ccc\nSize: 1\n'
FUT=$(date -u -d '+3 days' '+%a, %d %b %Y %H:%M:%S UTC')
PAS=$(date -u -d '-3 days' '+%a, %d %b %Y %H:%M:%S UTC')

# descripcion, carpeta, huella, codigo esperado, texto esperado
caso() {
  local salida cod
  salida=$(
    (
      # shellcheck source=/dev/null
      source "$S"
      bajar() { cp "$1" "$2"; }
      REPO=$2/apt/stable
      FPR=$3
      ARCH=amd64
      t=$(mktemp -d "$W/x.XXXXXX")
      buscar "$t"
      echo "VERSION=$VERSION SHA=$SHA TAMANO=$TAMANO"
    ) 2>&1
  )
  cod=$?
  espero "$1" "$4" "$5" "$salida" "$cod"
}

echo "== cadena de firmas"
armar "$W/ok" "$FUT" "$PKG"
caso "todo bien, elige 1.10.0 y no 1.0.0" "$W/ok" "$FP" 0 "VERSION=1.10.0 SHA=bbb TAMANO=222"
armar "$W/vie" "$PAS" "$PKG"
caso "indice vencido" "$W/vie" "$FP" 1 "vencido"
armar "$W/sin" "" "$PKG"
caso "Release sin Valid-Until" "$W/sin" "$FP" 1 "no trae Valid-Until"
armar "$W/raro" "ayer-no-se" "$PKG"
caso "fecha ilegible" "$W/raro" "$FP" 1 "no entiendo la fecha"
armar "$W/vacio" "$FUT" 'Package: otro\nVersion: 9\n\n'
caso "lista sin claude-desktop avisa y no se calla" "$W/vacio" "$FP" 1 "no encontre claude-desktop"
caso "huella equivocada" "$W/ok" "0000000000000000000000000000000000000000" 1 "huella esperada"
armar "$W/mal" "$FUT" "$PKG"
echo basura >> "$W/mal/apt/stable/dists/stable/main/binary-amd64/Packages"
caso "Packages alterado" "$W/mal" "$FP" 1 "no coincide"
armar "$W/fir" "$FUT" "$PKG"
echo x >> "$W/fir/apt/stable/dists/stable/Release"
caso "Release alterado despues de firmar" "$W/fir" "$FP" 1 "firma no es valida"
FIRMA=$W/kg2 armar "$W/otro" "$FUT" "$PKG"
caso "Release firmado por otra llave" "$W/otro" "$FP" 1 "firma no es valida"

echo "== instalar, actualizar, regresar y desinstalar con un .deb falso"
falso_deb() { # carpeta, marca
  local d=$1/src
  mkdir -p "$d/usr/lib/claude-desktop" "$d/usr/share/applications" "$d/usr/share/icons/hicolor/256x256/apps"
  printf '#!/bin/sh\necho %s\n' "$2" > "$d/usr/lib/claude-desktop/claude-desktop"
  chmod +x "$d/usr/lib/claude-desktop/claude-desktop"
  printf '[Desktop Entry]\nName=Claude\nExec=claude-desktop %%U\nIcon=claude-desktop\n' \
    > "$d/usr/share/applications/com.anthropic.Claude.desktop"
  : > "$d/usr/share/icons/hicolor/256x256/apps/claude-desktop.png"
  (cd "$d" && tar -czf ../data.tar.gz usr)
  printf '2.0\n' > "$1/debian-binary"
  (cd "$1" && ar rc claude.deb debian-binary data.tar.gz)
}
mkdir "$W/d1" "$W/d2"
falso_deb "$W/d1" uno
falso_deb "$W/d2" dos

flujo=$(
  (
    # shellcheck source=/dev/null
    source "$S"
    PREFIX=$W/p
    APP=$PREFIX/lib/claude-desktop
    UNIDADES=$W/u
    systemctl() { :; }

    desempacar "$W/d1/claude.deb" 1.0 >/dev/null
    echo "instalada1=$(instalada)"
    echo "lanzador1=$("$PREFIX/bin/claude-desktop")"
    echo "exec=$(grep -c "^Exec=$PREFIX/bin/claude-desktop" "$PREFIX/share/applications/com.anthropic.Claude.desktop")"
    echo "icono1=$([ -e "$PREFIX/share/icons/hicolor/256x256/apps/claude-desktop.png" ] && echo si || echo no)"

    desempacar "$W/d2/claude.deb" 2.0 >/dev/null
    echo "instalada2=$(instalada)"
    echo "lanzador2=$("$PREFIX/bin/claude-desktop")"
    echo "anterior=$(cat "$APP.anterior/.deb-version")"

    regresar >/dev/null
    echo "regresada=$(instalada)"
    echo "guardada=$(cat "$APP.anterior/.deb-version")"

    # sin --si y sin terminal tiene que negarse
    if (desinstalar "" >/dev/null 2>&1); then echo "sinsi=borro"; else echo "sinsi=cancelo"; fi
    echo "sigue=$([ -d "$APP" ] && echo si || echo no)"

    desinstalar --si >/dev/null
    echo "app=$([ -e "$APP" ] && echo si || echo no)"
    echo "anterior_final=$([ -e "$APP.anterior" ] && echo si || echo no)"
    echo "lanzador_final=$([ -e "$PREFIX/bin/claude-desktop" ] && echo si || echo no)"
    echo "desktop_final=$([ -e "$PREFIX/share/applications/com.anthropic.Claude.desktop" ] && echo si || echo no)"
    echo "icono_final=$([ -e "$PREFIX/share/icons/hicolor/256x256/apps/claude-desktop.png" ] && echo si || echo no)"
  ) 2>&1
)
for par in instalada1=1.0 lanzador1=uno exec=1 icono1=si instalada2=2.0 lanzador2=dos anterior=1.0 \
  regresada=1.0 guardada=2.0 sinsi=cancelo sigue=si app=no anterior_final=no lanzador_final=no \
  desktop_final=no icono_final=no; do
  if grep -qx -- "$par" <<<"$flujo"; then ok "$par"; else no "$par (salida: $flujo)"; fi
done

echo
echo "pasaron $bien, fallaron $mal"
[ "$mal" -eq 0 ]
