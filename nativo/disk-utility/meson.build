# Disk Utility (mac-disk-utility): la ventana de Catalina sobre udisks2, por D-Bus (sin libudisks2-dev). DISENO.md dice de
# dónde sale cada cosa y qué es hipótesis.
disk_utility_fuentes = files('du_guardas.vala', 'du_formatos.vala', 'du_motor.vala', 'du_detalle.vala', 'du_hojas.vala',
  'du_particion.vala', 'du_menus.vala', 'du_ventana.vala', 'du_main.vala')

executable('mac-disk-utility', disk_utility_fuentes,
  dependencies: [libmacos_dep, gtk_dep, glib_dep, gio_dep, json_dep, posix_dep, m_dep],
  install: false)
