#!/usr/bin/env bash
# install-sapos/calamares/guiones/cargador-mac.sh ROOT — el cargador EFI de sapOS (tema/arranque/cargador), DESPUÉS de
# GRUB: GRUB queda instalado y primero en BootOrder, de respaldo. «sapos-arranque-instalar instalador» (del disco
# instalado, en el chroot, con efivarfs que monta Calamares) lo copia a \EFI\sapos y lo deja SOLO para el primer
# arranque (BootNext); si ese arranque llega a la sesión, sapos-arranque-ok lo deja predeterminado, y si no, se queda
# GRUB. Solo en un modelo probado, sin Secure Boot y nunca en una T2 (lo decide él). El modelo sale de equipo.json del
# vivo: en el chroot no está. Pase lo que pase, la instalación sigue.
source "$(dirname "$(readlink -f "$0")")/comun.sh"
I=/usr/local/lib/sapos/sapos-arranque-instalar
[ -x "$ROOT$I" ] || { dice "⚠ el disco instalado no trae $I: se queda GRUB"; exit 0; }
MODELO="$(equipo identificador || true)"
[ -n "$MODELO" ] || { dice "⚠ sin el modelo (equipo.json del vivo): se queda GRUB"; exit 0; }
dice "cargador de sapOS para $MODELO (GRUB de respaldo)"
en_destino env SAPOS_MODELO="$MODELO" "$I" instalador 2>&1 | sed "s/^/sapos:   /" || dice "⚠ el cargador no quedó: se queda GRUB"
exit 0
