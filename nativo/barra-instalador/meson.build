# La barra de menús de la sesión del instalador de sapOS (y de Xfce con --escritorio): el menú Apple, los menús fijos
# del Installer de la Mac y los de las demás apps por org.mintmacos.Menu1 (install-sapos/DISENO-INSTALADOR.md, 1.2).
executable('mac-barra-instalador', files('barra_main.vala'),
  dependencies: [dependency('x11'), dependency('libwnck-3.0'), gtk_dep, gtk_x11_dep, glib_dep, gio_dep, posix_dep],
  c_args: ['-DWNCK_I_KNOW_THIS_IS_UNSTABLE'],
  install: false)
