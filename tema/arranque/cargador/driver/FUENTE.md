# El fuente del driver de ext4 (GPL)

`ext4_x64.efi` es el driver de rEFInd 0.13.2, tal cual viene en el paquete binario de Ubuntu `refind` 0.13.2-1 (noble):
`/usr/share/refind/refind/drivers_x64/ext4_x64.efi`, sha256 en `ext4_x64.efi.sha256`. La licencia está en
`copyright-refind` (el `copyright` del paquete): `fsw_ext4` GPL-2+, núcleo fsw BSD-3-clause, armado GPL-3+.

El fuente correspondiente va con el binario: en el medio de instalación de sapOS (la ISO), en `/sources/refind/`, el
paquete fuente `refind` 0.13.2-1 (`refind_0.13.2-1.dsc`, `refind_0.13.2.orig.tar.gz`, `refind_0.13.2-1.debian.tar.xz`
y `SHA256SUMS`). La copia de la casa está en http://apt.koralis.internal/fuentes/refind/ (Infra, 12-11-2026), de donde
la toma construir.sh. También en Ubuntu (`apt-get source refind`) y en https://www.rodsbooks.com/refind.

Armarlo: en la carpeta del fuente, con gnu-efi, `make fs_gnuefi`; los drivers quedan en `drivers_x64/`.
