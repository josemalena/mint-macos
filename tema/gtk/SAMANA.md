# Samaná: el tema GTK de Monterey

Encima de Constanza (Mojave-gtk-theme con lo propio). `construir.sh` con `TEMA_BASE=Samana` arma las 16 variantes
(`Samana-Claro`, `Samana-Oscuro` y los 8 acentos de Monterey en cada una) y les pone al final `gtk-3.0/samana.css`,
compilado de `_samana.scss` con `$claro` y `$acento_azul` según la variante. El borde de xfwm4 es el de Monterey
(`tema/xfwm4-monterey.py`; los semáforos de la Mac solo en la ISO personal).

- Los colores van con nombre (`@samana_*`) y Fynder los usa: un solo lugar.
- Medidos en las capturas de Monterey 12.7.6 (referencias/monterey-20261015). Monterey tiñe ventanas y menús con el
  fondo de pantalla: los valores van sin tinte y son hipótesis hasta las capturas con «Allow wallpaper tinting» apagado.
- Con el acento azul, los valores medidos; con otro, la selección y el resaltado de los menús toman el acento de la
  variante (`@theme_selected_bg_color`).
- Se activa solo: `escritorio/primera-sesion.sh --tema-xfce` cambia la base Constanza por la de la versión de macOS
  activa (Monterey → Samana) si el tema está instalado, al cambiar Appearance o la versión.

## Límites conocidos

- **Rayas alternas en las listas:** GTK 3 no deja pintarlas desde el tema en un GtkTreeView cualquiera; solo salen si la
  app las pide. Las apps nuestras (Fynder) las ponen; las de terceros quedan sin rayas (Planner, 15-11-2026).
- **Glifos del lateral en el color de acento:** solo se tiñen los íconos simbólicos; los del lateral salen de Constanza
  como PNG grises. Va con los íconos (parte 8).
