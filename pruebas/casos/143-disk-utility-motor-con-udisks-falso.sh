# caso: Disk Utility: las guardas (el disco del sistema, el modo loop) y Erase, Partition, First Aid, Mount y Eject, contra un udisks de mentira en un bus propio; ningún disco de verdad
# límite: 120
prueba() {
  requiere mac-disk-utility dbus-daemon python3
  comprobar "las comprobaciones de nativo/disk-utility/pruebas/correr.sh" \
    bash "$MINT_MACOS_REPO/nativo/disk-utility/pruebas/correr.sh" "$(command -v mac-disk-utility)"
}
