/*
 * El fondo de la barra de Monterey: translúcida sobre el fondo de pantalla (capturas 02-barra-menu-estado-reloj: sobre
 * el morado se ve morado). Sin compositor no hay transparencia de verdad, así que la barra pinta ella misma la franja de
 * arriba del fondo de pantalla del usuario (el mismo que vigila login/fondo.sh: org.cinnamon.desktop.background
 * picture-uri, en «zoom» como el escritorio), difuminada, con un velo: negro al 22 % en oscuro, blanco al 45 % en claro.
 * Sin fondo de pantalla, el gris de sapOS (#3D3D3D).
 */
namespace Barra {

    /* La franja de arriba del fondo, del ancho de la pantalla y `alto` de alto, ya difuminada; o null. */
    Gdk.Pixbuf? franja_del_fondo (int ancho, int alto_pantalla, int alto) {
        return recorte_del_fondo (ancho, alto_pantalla, 0, 0, ancho, alto);
    }

    /* Un pedazo del fondo de pantalla (en «zoom» sobre la pantalla entera), difuminado; o null. Lo usan la barra y el
       Notification Center, que en Monterey flota sobre el fondo. */
    Gdk.Pixbuf? recorte_del_fondo (int ancho, int alto_pantalla, int rx, int ry, int rw, int rh) {
        string? ruta = null;
        try {
            var fuente = SettingsSchemaSource.get_default ().lookup ("org.cinnamon.desktop.background", true);
            if (fuente != null) {
                var uri = new Settings ("org.cinnamon.desktop.background").get_string ("picture-uri");
                if (uri.has_prefix ("file://")) ruta = Filename.from_uri (uri);
            }
        } catch (Error e) {}
        if (ruta == null || !FileUtils.test (ruta, FileTest.IS_REGULAR)) return null;
        try {
            // «zoom»: que cubra la pantalla entera, centrado, y lo que sobra se corta (como el escritorio).
            var img = new Gdk.Pixbuf.from_file (ruta);
            double k = double.max ((double) ancho / img.width, (double) alto_pantalla / img.height);
            int w = (int) Math.ceil (img.width * k), h = (int) Math.ceil (img.height * k);
            var cubre = img.scale_simple (w, h, Gdk.InterpType.BILINEAR);
            int x = (w - ancho) / 2 + rx, y = (h - alto_pantalla) / 2 + ry;
            var tira = new Gdk.Pixbuf.subpixbuf (cubre, x, y, rw, rh).copy ();
            // El difuminado: achicar a 1/12 y volver a estirar (suave y barato).
            var chica = tira.scale_simple (int.max (1, rw / 12), int.max (1, rh / 12 + 1), Gdk.InterpType.BILINEAR);
            return chica.scale_simple (rw, rh, Gdk.InterpType.BILINEAR);
        } catch (Error e) {
            return null;
        }
    }

    /* Lo pinta la ventana de la barra antes de sus menús: el pedazo de fondo de pantalla y, encima, el velo. */
    void pintar_fondo_barra (Cairo.Context c, Gdk.Pixbuf? franja, int ancho, int alto, bool con_velo = true) {
        if (franja != null) {
            Gdk.cairo_set_source_pixbuf (c, franja, 0, 0);
            c.paint ();
        } else {
            c.set_source_rgb (0x3d / 255.0, 0x3d / 255.0, 0x3d / 255.0);
            c.paint ();
        }
        if (con_velo) pintar_velo_barra (c, ancho, alto);
    }

    void pintar_velo_barra (Cairo.Context c, int ancho, int alto) {
        if (oscuro ()) c.set_source_rgba (0, 0, 0, 0.22); else c.set_source_rgba (1, 1, 1, 0.45);
        c.rectangle (0, 0, ancho, alto);
        c.fill ();
    }
}
