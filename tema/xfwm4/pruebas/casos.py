import os,sys; 
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'contrato.py')).read().split('# niveles')[0]; exec(src)
R.clear()
m=v('madre',tam=(600,400),pos=(200,150)); o=v('otra',pos=(700,300))
ex=[int(x) for x in sh('xprop','-id',str(xid(m)),'_NET_FRAME_EXTENTS').split('=')[1].split(',')]
cer=[]; m.connect('delete-event',lambda *a:(cer.append(1),True)[1])
def barrer():
    sh('xdotool','windowactivate',str(xid(m))); esp(150); a=g(m)
    for x in range(a[0]+a[2]-70,a[0]+a[2]+2,8):
        sh('xdotool','mousemove',str(x),str(a[1]-ex[2]//2)); 
        if '_NET_WM_STATE_MAX' in sh('xprop','-id',str(xid(m)),'_NET_WM_STATE') or 'Iconic' in sh('xprop','-id',str(xid(m)),'WM_STATE'):
            m.unmaximize(); sh('xdotool','windowactivate',str(xid(m))); esp(250); 
        sh('xdotool','click','1'); esp(60)
sh('xdotool','windowactivate',str(xid(m))); esp(300); a=g(m); xc=a[0]+a[2]-11
sh('xdotool','mousemove',str(xc),str(a[1]-ex[2]//2)); esp(100); sh('xdotool','click','1'); esp(400)
ok('sin hoja, el botón de cerrar funciona',bool(cer))
h=v('hoja',T.DIALOG,tr=m,rol='sheet',deco=False,tam=(300,140)); cen=lambda a,b: abs((a[0]+a[2]/2)-(b[0]+b[2]/2))<=1; ok('acepta el rol sheet de Gershwin',cen(g(m),g(h)) and (g(h)[1]>g(m)[1] if centrada else g(h)[1]==g(m)[1]),(g(m),g(h)))
cer.clear(); a2=g(m); sh('xdotool','mousemove',str(xc+a2[0]-a[0]),str(a2[1]-ex[2]//2)); sh('xdotool','click','1'); esp(300); esp(500); ok('con hoja, el botón de cerrar no hace nada',not cer)
h2=v('hoja2',T.DIALOG,tr=h,rol='mint-macos-hoja',deco=False,tam=(200,80)); p0=(g(m),g(h),g(h2)); sh('xdotool','windowmove',str(xid(m)),'250','260'); esp(300)
p1=(g(m),g(h),g(h2)); dd=[(y[0]-x[0],y[1]-x[1]) for x,y in zip(p0,p1)]; ok('hoja sobre hoja se mueve en cadena',dd[0]!=(0,0) and dd[0]==dd[1]==dd[2],dd)
h2.destroy(); h.destroy(); esp(400); cer.clear(); a2=g(m); sh('xdotool','mousemove',str(a2[0]+a2[2]-11),str(a2[1]-ex[2]//2)); esp(100); sh('xdotool','click','1'); esp(400); ok('al cerrar la hoja, el botón vuelve a funcionar',bool(cer))
b=Gtk.Window(title='barra'); b.set_type_hint(T.DOCK); b.set_default_size(1280,24); b.realize(); W[xid(b)]='barra'; nivel(b,24)
sh('xprop','-id',str(xid(b)),'-f','_NET_WM_STRUT_PARTIAL','32c','-set','_NET_WM_STRUT_PARTIAL','0,0,24,0,0,0,0,0,0,1279,0,0'); b.move(0,0); b.show_all(); esp(500)
m.maximize(); esp(400); ok('maximizar respeta la barra',g(m)[1]-24>=24,g(m)); m.unmaximize(); esp(300)
m.fullscreen(); esp(400); m.unfullscreen(); esp(400); o.present(); esp(300); p=pila(); ok('salir de pantalla completa devuelve la capa normal',p.index('madre')<p.index('otra')<p.index('barra'),' < '.join(p))
c=v('dialogo normal',T.DIALOG,tr=m,modal=True); ok('un diálogo sin rol sigue como antes',abs(g(c)[1]-g(m)[1])>3 and p is not None,(g(m),g(c)))
print('%d de %d'%(sum(R),len(R)))
sys.exit(0 if all(R) else 1)
