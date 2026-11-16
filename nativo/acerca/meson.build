# About This Mac / About This PC. Lo comparten el binario suelto y el residente mac-ventanas.
# perfil_macos_vala lo define launchpad/meson.build, que va antes en nativo/meson.build.
acerca_lib_fuentes = files('acerca_datos.vala', 'acerca_ventana.vala') + [perfil_macos_vala]

executable('mac-acerca', acerca_lib_fuentes + files('acerca_main.vala'),
  dependencies: [libmacos_dep, gtk_dep, glib_dep, gio_dep, json_dep, posix_dep, m_dep],
  install: false)
