# Extensiones de Cinnamon

```
./instalar.sh              # copia las extensiones a ~/.local/share/cinnamon/extensions
./instalar.sh --encender   # además las enciende, sin apagar las que ya estén
```

Antes de tocar `enabled-extensions` respalda en
`~/.local/share/respaldos/extensiones-<fecha>/` y deja ahí **`volver.sh`**, que deja
todo como estaba.

| Extensión | Qué hace |
|---|---|
| `cmdtab@macos` | el ⌘Tab de Catalina; encendida reemplaza el selector de Cinnamon, apagada vuelve el de Cinnamon |
| `sombras@macos` | la sombra de las ventanas con lo medido en la Mac (`apps/efectos.json` del perfil, por Meta.ShadowFactory); sin sombra medida queda la de Cinnamon |
| `misioncontrol@macos` | ⌃↑ todas las ventanas, ⌃↓ las de la app del frente, ⌃← ⌃→ entre escritorios (necesita la capa `[control]` de `keyd/default.conf`) |
| `entrada@macos` | la espera de Catalina al iniciar sesión (abajo) |
| `magiclamp.sh` y `parches/` | el efecto genio de [Magic Lamp](https://github.com/klangman/CinnamonMagicLamp) (de klangman, no es de este repo): se baja en un commit fijo y se le aplica `parches/magiclamp-sin-icono-va-al-dock.patch` (una ventana sin ícono en el panel va al Dock) |

## entrada@macos: la espera al iniciar sesión

Después de poner la clave, Catalina deja el fondo solo y muestra la barra de menú con
un fundido cuando todo lo que se espera ya está. La extensión oculta el panel **por
opacidad** (no con `hide()`: así no cambia el espacio de las ventanas ni salta nada)
y lo muestra bajando desde arriba con un fundido de 500 ms, ya completo (José, 12-11-2026:
nunca «Fynder» sin sus menús). Espera siempre el menú completo: el marcador
`$XDG_RUNTIME_DIR/mint-macos-menu-listo` con el id de la sesión, que escribe
`globalmenu@macos` cuando pintó dos menús o más (si ese applet no está, no se espera). Y además,
cuando llega:

1. el marcador `$XDG_RUNTIME_DIR/mint-macos-listo` con el id de **esta** sesión
   (`$XDG_SESSION_ID`), que escribe `fynder-desktop` cuando iCloud montó y el Finder
   leyó el disco; o, mientras `fynder-desktop` no lo escriba,
2. iCloud montado (si `~/Desktop` vive ahí), `~/Desktop` legible y 1.5 s de aire.

**Tope de 150 s** (`TOPE_S` en `extension.js`): si nada llega, la barra sale igual,
nunca se queda sin ella. Solo actúa al entrar a la sesión: el marcador
`mint-macos-entrada` guarda el id de la sesión que ya pasó, así que reiniciar Cinnamon
o encender la extensión con la sesión andando no toca la barra. El Dock entra después:
`escritorio/primera-sesion.sh --dock` espera `mint-macos-entrada` de esta sesión (mismo tope)
y arranca Muelle subiendo desde abajo.
