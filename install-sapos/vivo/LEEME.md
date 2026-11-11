# install-sapos/vivo

Lo que hace que la memoria arranque como macOS Recovery. Va en el paquete `sapos-instalador` (solo en vivo:
`quitar-vivo.sh` lo quita del disco instalado). Ver `install-sapos/DISENO-INSTALADOR.md`.

| Archivo | Dónde va | Qué hace |
|---|---|---|
| `sapos-vivo.service`, `sapos-vivo.sh` | `/usr/lib/systemd/system`, `/usr/lib/sapos-instalador` | Antes de lightdm y solo con `boot=casper`: la sesión del inicio automático según `sapos.sesion=` del arranque (`instalador`, `cinnamon` o `xfce`). |
| `sapos-instalador.desktop` | `/usr/share/xsessions` | La sesión «Install sapOS». |
| `sesion-instalador.sh` | `/usr/lib/sapos-instalador` | xfwm4, `mac-ventanas --residente` (Menu1), `mac-polkit`, `mac-barra-instalador` y `mac-utilidades-sapos`. |
| `sapos-instalar` | `/usr/bin` | Calamares como root, con el registro en `/run/sapos-instalador` para Installer Log. |

Las sesiones «Try sapOS (Cinnamon)» y «Try sapOS (Xfce)» son las de siempre. En Xfce la barra de menús de la Mac
sería `mac-barra-instalador --escritorio`; ponerla en lugar del panel de Xfce es parte del paso a Xfce, que espera la
decisión de José (después del 15-11).
