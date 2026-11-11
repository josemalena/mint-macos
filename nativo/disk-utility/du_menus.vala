/*
 * La barra de menús de Disk Utility (MainMenu.nib de Disk Utility 10.15.8, visor-nib/catalina): File, Edit, Images, View, Window
 * y Help, con los atajos de la Mac (⌘ es Ctrl con keyd). El menú «Disk Utility» (About, Hide, Quit) lo pone appmenu@macos.
 * Lo que esta versión hace tiene su acción en la ventana (win.*); el resto va en gris hasta que se implemente.
 */
namespace Discos {
    class Menus {
        const string NADA = "win.sin-implementar";

        static MenuItem it (string etiqueta, string accion, string? accel = null) {
            var i = new MenuItem (etiqueta, accion);
            if (accel != null) i.set_attribute_value ("accel", new Variant.string (accel));
            return i;
        }

        static MenuItem radio (string etiqueta, string accion, string objetivo, string? accel = null) {
            var i = new MenuItem (etiqueta, null);
            i.set_action_and_target_value (accion, new Variant.string (objetivo));
            if (accel != null) i.set_attribute_value ("accel", new Variant.string (accel));
            return i;
        }

        public static MenuModel construir () {
            var barra = new Menu ();

            var archivo = new Menu ();
            var imagen = new Menu ();
            imagen.append_item (it ("Blank Image...", NADA, "<Primary>n"));
            var imagen2 = new Menu ();
            imagen2.append_item (it ("Image from Folder...", NADA, "<Primary><Shift>n"));
            imagen2.append_item (it ("Image from \"Selection\"", NADA, "<Primary><Alt>n"));
            imagen.append_section (null, imagen2);
            var a1 = new Menu ();
            a1.append_submenu ("New Image", imagen);
            a1.append_item (it ("Open Disk Image…", NADA, "<Primary><Alt>o"));
            a1.append_item (it ("Close", "win.cerrar", "<Primary>w"));
            archivo.append_section (null, a1);
            var a2 = new Menu ();
            a2.append_item (it ("Get Info", "win.info", "<Primary>i"));
            a2.append_item (it ("Show in Finder", "win.mostrar-en-finder"));
            archivo.append_section (null, a2);
            var a3 = new Menu ();
            a3.append_item (it ("Run First Aid...", "win.auxilios"));
            archivo.append_section (null, a3);
            var a4 = new Menu ();
            a4.append_item (it ("Rename", NADA));
            a4.append_item (it ("Mount", "win.montar"));
            a4.append_item (it ("Eject", "win.expulsar", "<Primary>e"));
            a4.append_item (it ("Enable Journaling", NADA));
            a4.append_item (it ("Change Password...", NADA));
            archivo.append_section (null, a4);
            var a5 = new Menu ();
            a5.append_item (it ("RAID Assistant...", NADA));
            archivo.append_section (null, a5);
            barra.append_submenu ("File", archivo);

            var edicion = new Menu ();
            var e1 = new Menu ();
            e1.append_item (it ("Restore...", NADA, "<Primary><Shift>r"));
            e1.append_item (it ("Partition...", "win.particion", "<Primary><Shift>p"));
            e1.append_item (it ("Erase...", "win.borrar", "<Primary><Shift>e"));
            e1.append_item (it ("Convert to APFS…", NADA));
            e1.append_item (it ("Add APFS Volume…", NADA));
            e1.append_item (it ("Delete APFS Volume…", NADA));
            edicion.append_section (null, e1);
            var e2 = new Menu ();
            e2.append_item (it ("Undo", NADA, "<Primary>z"));
            e2.append_item (it ("Redo", NADA, "<Primary><Shift>z"));
            edicion.append_section (null, e2);
            var e3 = new Menu ();
            e3.append_item (it ("Cut", NADA, "<Primary>x"));
            e3.append_item (it ("Copy", NADA, "<Primary>c"));
            e3.append_item (it ("Paste", NADA, "<Primary>v"));
            e3.append_item (it ("Delete", NADA));
            e3.append_item (it ("Select All", NADA, "<Primary>a"));
            edicion.append_section (null, e3);
            var e4 = new Menu ();
            var buscar = new Menu ();
            buscar.append_item (it ("Find…", NADA, "<Primary>f"));
            buscar.append_item (it ("Find and Replace…", NADA, "<Primary><Alt>f"));
            buscar.append_item (it ("Find Next", NADA, "<Primary>g"));
            buscar.append_item (it ("Find Previous", NADA, "<Primary><Shift>g"));
            buscar.append_item (it ("Use Selection for Find", NADA));
            buscar.append_item (it ("Jump to Selection", NADA, "<Primary>j"));
            e4.append_submenu ("Find", buscar);
            var ortografia = new Menu ();
            ortografia.append_item (it ("Show Spelling and Grammar", NADA, "<Primary>colon"));
            ortografia.append_item (it ("Check Document Now", NADA, "<Primary>semicolon"));
            e4.append_submenu ("Spelling and Grammar", ortografia);
            var sustituciones = new Menu ();
            sustituciones.append_item (it ("Show Substitutions", NADA));
            e4.append_submenu ("Substitutions", sustituciones);
            var transformaciones = new Menu ();
            transformaciones.append_item (it ("Make Upper Case", NADA));
            transformaciones.append_item (it ("Make Lower Case", NADA));
            transformaciones.append_item (it ("Capitalize", NADA));
            e4.append_submenu ("Transformations", transformaciones);
            var habla = new Menu ();
            habla.append_item (it ("Start Speaking", NADA));
            habla.append_item (it ("Stop Speaking", NADA));
            e4.append_submenu ("Speech", habla);
            edicion.append_section (null, e4);
            barra.append_submenu ("Edit", edicion);

            var imagenes = new Menu ();
            var i1 = new Menu ();
            i1.append_item (it ("Verify...", NADA));
            i1.append_item (it ("Add Checksum...", NADA));
            i1.append_item (it ("Convert...", NADA));
            i1.append_item (it ("Resize...", NADA));
            imagenes.append_section (null, i1);
            var i2 = new Menu ();
            i2.append_item (it ("Scan Image For Restore...", NADA));
            imagenes.append_section (null, i2);
            barra.append_submenu ("Images", imagenes);

            var ver = new Menu ();
            var v1 = new Menu ();
            v1.append_item (radio ("Show Only Volumes", "win.ver", "volumenes", "<Primary>1"));
            v1.append_item (radio ("Show All Devices", "win.ver", "dispositivos", "<Primary>2"));
            ver.append_section (null, v1);
            var v2 = new Menu ();
            v2.append_item (it ("Show Sidebar", "win.barra-lateral", "<Primary><Alt>s"));
            ver.append_section (null, v2);
            var v3 = new Menu ();
            v3.append_item (it ("Show Toolbar", NADA, "<Primary><Alt>t"));
            v3.append_item (it ("Customize Toolbar…", NADA));
            ver.append_section (null, v3);
            barra.append_submenu ("View", ver);

            var ventana = new Menu ();
            var w1 = new Menu ();
            w1.append_item (it ("Minimize", "win.minimizar", "<Primary>m"));
            ventana.append_section (null, w1);
            var w2 = new Menu ();
            w2.append_item (it ("Disk Utility", "win.principal", "<Primary>d"));
            ventana.append_section (null, w2);
            var w3 = new Menu ();
            w3.append_item (it ("Bring All to Front", "win.principal"));
            ventana.append_section (null, w3);
            barra.append_submenu ("Window", ventana);

            var ayuda = new Menu ();
            ayuda.append_item (it ("Disk Utility Help", NADA, "<Primary><Shift>question"));
            barra.append_submenu ("Help", ayuda);
            return barra;
        }
    }
}
