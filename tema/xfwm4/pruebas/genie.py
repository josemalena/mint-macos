import os,sys
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'contrato.py')).read().split('# niveles')[0]); R.clear()
# Con 1500 ms (SAPOS_MINIMIZAR_MS) da tiempo a mirar a media animación. Madre roja, hoja azul, fondo negro.
css=Gtk.CssProvider(); css.load_from_data(b'.roja{background:#f00;background-image:none} .azul{background:#00f;background-image:none}')
Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(),css,900)
raiz=Gdk.get_default_root_window()
def color(x,y):
    p=Gdk.pixbuf_get_from_window(raiz,x,y,1,1).get_pixels(); return tuple(p[:3])
azul=lambda c:c[2]>150 and c[0]<100
roja=lambda c:c[0]>150 and c[2]<100
def cuenta(f):
    b=Gdk.pixbuf_get_from_window(raiz,0,0,1280,800); d=b.get_pixels(); s=b.get_rowstride(); k=b.get_n_channels()
    return sum(1 for y in range(0,800,8) for x in range(0,1280,8) if f(d[y*s+x*k:y*s+x*k+3]))
m=v('madre',tam=(600,400),pos=(340,80)); m.get_style_context().add_class('roja')
sh('xprop','-id',str(xid(m)),'-f','_NET_WM_ICON_GEOMETRY','32c','-set','_NET_WM_ICON_GEOMETRY','620, 740, 48, 48')
h=v('hoja',T.DIALOG,tr=m,rol='mint-macos-hoja',deco=False,tam=(300,140)); h.get_style_context().add_class('azul'); esp(400)
c=g(h); cx,cy=c[0]+c[2]//2,c[1]+c[3]//2; a0,r0=cuenta(azul),cuenta(roja)
ok('madre roja con su hoja azul',azul(color(cx,cy)) and r0>100,(a0,r0))
sh('xdotool','windowminimize',str(xid(m))); esp(250)
ok('al minimizar, la hoja viaja con su madre',cuenta(azul)>a0*0.5 and cuenta(roja)>r0*0.4,(cuenta(azul),cuenta(roja)))
esp(1800); ok('minimizada: no queda nada pintado',cuenta(azul)<=2 and cuenta(roja)<=2,(cuenta(azul),cuenta(roja)))
sh('xdotool','windowactivate',str(xid(m))); esp(250); a1,r1=cuenta(azul),cuenta(roja)
ok('al restaurar, la hoja no aparece antes que su madre',not(a1>a0*0.6 and r1<r0*0.4),(a1,r1))
esp(1900); ok('al terminar, las dos completas y en su sitio',abs(cuenta(azul)-a0)<=a0*0.05 and abs(cuenta(roja)-r0)<=r0*0.05 and azul(color(cx,cy)),(cuenta(azul),cuenta(roja)))
sh('xdotool','windowminimize',str(xid(m))); esp(300); sh('xdotool','windowactivate',str(xid(m))); esp(2200)
ok('volver a media animación no deja la hoja escondida',abs(cuenta(azul)-a0)<=a0*0.05 and abs(cuenta(roja)-r0)<=r0*0.05,(cuenta(azul),cuenta(roja)))
h.destroy(); esp(400); ok('al cerrar la hoja queda la madre entera',cuenta(azul)<=2 and roja(color(cx,cy)),(cuenta(azul),cuenta(roja),color(cx,cy)))
print('%d de %d'%(sum(R),len(R)))
sys.exit(0 if all(R) else 1)
