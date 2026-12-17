# 🤖 claude-fedora

Instalador **no oficial** de [Claude Desktop](https://code.claude.com/docs/en/desktop-linux.md) para Fedora.

> ⚠️ **No está afiliado ni respaldado por Anthropic.** Anthropic solo soporta oficialmente Claude Desktop en Debian 12+ y Ubuntu 22.04+ (y sigue en beta). Esto es una utilidad mía para usarlo en Fedora, por mi cuenta y riesgo.

El script **no incluye ni redistribuye nada de Claude**: solo baja el paquete oficial del repositorio de Anthropic, comprueba que es auténtico y lo deja en tu carpeta de usuario.

## ✨ Qué hace

- 🔐 **Verifica todo** antes de instalar (mira la sección de abajo).
- 🙅 **Sin sudo.** Todo queda en `~/.local`, el sistema no se toca.
- ⏪ **Guarda la versión anterior** para que puedas regresar si algo sale mal.
- 🔔 **Te avisa** una vez al día si hay versión nueva (opcional), pero nunca instala solo.
- 🧹 **Se desinstala limpio**, sin dejar basura.

## 🚀 Uso

```bash
./claude-fedora.sh ver            # revisa si hay versión nueva, no instala nada
./claude-fedora.sh instalar       # instala o actualiza (cierra Claude antes)
./claude-fedora.sh regresar       # vuelve a la versión que tenías antes
./claude-fedora.sh desinstalar    # quita la app, tus chats y tu config no se tocan
./claude-fedora.sh avisar on      # aviso diario si hay versión nueva
./claude-fedora.sh avisar off     # quita el aviso
```

Claude Desktop **no se actualiza solo** en Linux, así que de vez en cuando corre `ver` (o activa `avisar on`) y luego `instalar`.

## 📦 Requisitos

Fedora con estas herramientas (casi todas ya vienen instaladas):

```bash
sudo dnf install curl gnupg2 binutils tar gawk coreutils procps-ng
```

Si algo falta, el script te lo dice con el comando exacto. Para el aviso diario también necesitas `libnotify` (`notify-send`).

## 🔐 Cómo verifica que el paquete es auténtico

Se revisa toda la cadena antes de instalar nada, y si cualquier paso falla el script se detiene:

1. **Llave de Anthropic.** Se baja y solo se acepta si tiene la huella `31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE`. Compárala tú mismo con la que aparece en la [documentación oficial](https://code.claude.com/docs/en/desktop-linux.md).
2. **Índice firmado.** El archivo `Release` debe traer una firma válida de esa llave.
3. **Sin índices viejos.** Se rechaza si ya pasó su fecha `Valid-Until`.
4. **Lista de paquetes.** `Packages` debe coincidir con el SHA256 que dice el índice firmado.
5. **El paquete.** El `.deb` debe coincidir con el SHA256 de esa lista.
6. **Sin retrocesos.** No te deja "actualizar" a una versión más vieja que la tuya.

Además solo se usa HTTPS, las descargas se rinden si el internet se traba, y **no se ejecutan los scripts que trae el `.deb`**: solo se desempaca el contenido.

## 📍 Dónde queda todo

| Qué | Dónde |
|---|---|
| La app | `~/.local/lib/claude-desktop` |
| La versión anterior | `~/.local/lib/claude-desktop.anterior` |
| El lanzador | `~/.local/bin/claude-desktop` |
| Entrada del menú | `~/.local/share/applications/com.anthropic.Claude.desktop` |
| Iconos | `~/.local/share/icons/hicolor/` |
| Aviso diario | `~/.config/systemd/user/claude-fedora-aviso.*` |

Tus chats y tu configuración (`~/.config/Claude`) **nunca se tocan**, ni siquiera al desinstalar.

## 🖥️ Sistemas

| Sistema | Estado |
|---|---|
| Fedora 45, x86_64 | ✅ Es donde lo uso |
| Fedora en arm64 | 🤔 El script lo contempla, pero no lo he probado |
| Otras distros con RPM o Arch | 🤔 Sin probar |
| Debian 12+ / Ubuntu 22.04+ | ➡️ Usa el [apt oficial](https://code.claude.com/docs/en/desktop-linux.md), no este script |

## ⚠️ Cosas a tener en cuenta

- Es una **beta** de Anthropic en Linux. Funciones como Computer Use no están soportadas, y Cowork necesita virtualización (KVM, QEMU) que **no he probado** con este script.
- El lanzador fuerza el tema oscuro de GTK si tu GNOME está en modo oscuro.
- Si Anthropic cambia su repositorio o rota su llave, el script se detiene con un error en vez de instalar algo dudoso. En ese caso hay que actualizar la huella del script.
- Para recordar tu sesión la app usa el llavero del sistema (GNOME Keyring o KDE Wallet). Sin un llavero desbloqueado tendrás que iniciar sesión cada vez que la abras.

## 🧪 Pruebas

```bash
bash tests/prueba.sh
```

Prueban la cadena de verificación con una llave y un servidor falsos (incluyendo índices vencidos, archivos alterados y firmas de otra llave), y el ciclo instalar, actualizar, regresar y desinstalar con un `.deb` de mentira. No usan internet ni tocan tu instalación real.
