import gi,subprocess,sys
gi.require_version('Gtk','3.0'); gi.require_version('GdkX11','3.0')
from gi.repository import Gtk,GLib,Gdk,GdkX11
def sh(*a): return subprocess.run(a,capture_output=True,text=True).stdout.strip()
def esp(ms):
    l=GLib.MainLoop(); GLib.timeout_add(ms,l.quit); l.run()
R=[]
def ok(n,c,x=''): R.append(c); print(('PASA  ' if c else 'FALLA ')+n+(' — '+str(x) if x!='' else ''))
W={}
xid=lambda w:w.get_window().get_xid()
def nivel(w,n): sh('xprop','-id',str(xid(w)),'-f','_SAPOS_NIVEL','32c','-set','_SAPOS_NIVEL',str(n))
def v(n,hint=None,above=False,tr=None,rol=None,niv=None,tam=(300,200),pos=None,deco=True,modal=False):
    w=Gtk.Window(title=n); w.set_default_size(*tam)
    if hint is not None: w.set_type_hint(hint)
    if tr: w.set_transient_for(tr)
    if rol: w.set_role(rol)
    if modal: w.set_modal(True)
    if above: w.set_keep_above(True)
    w.set_decorated(deco); w.realize()
    if niv is not None: nivel(w,niv); 
    if pos: w.move(*pos)
    w.show_all(); esp(350); W[xid(w)]=n; return w
def pila():
    s=[int(x,16) for x in sh('xprop','-root','_NET_CLIENT_LIST_STACKING').split('#')[1].split(',')]
    return [W[x] for x in s if x in W]
def g(w):
    k=w.get_window(); _,x,y=k.get_origin(); s=k.get_geometry(); return (x,y,s.width,s.height)
T=Gdk.WindowTypeHint
centrada=len(sys.argv)>1 and sys.argv[1]=='centrada'
# niveles
b=v('barra',T.DOCK,niv=24); d=v('dock',T.DOCK); f=v('flotante',above=True); n=v('normal'); e=v('escritorio',T.DESKTOP); dl=v('darling3',above=True,niv=3)
p=pila(); ok('orden escritorio<normal<flotantes<dock<barra',p[0]=='escritorio' and p[1]=='normal' and set(p[2:4])=={'flotante','darling3'} and p[4:]==['dock','barra'],' < '.join(p))
sh('xdotool','windowactivate',str(xid(n))); esp(300); p=pila(); ok('activar una normal no pasa a las flotantes',p.index('normal')<min(p.index('flotante'),p.index('darling3')),' < '.join(p))
nivel(n,3); esp(300); p=pila(); ok('cambiar de nivel la deja arriba del nuevo',p.index('normal')>max(p.index('flotante'),p.index('darling3')) and p.index('normal')<p.index('dock'),' < '.join(p))
fs=v('completa'); fs.fullscreen(); esp(500); p=pila(); ok('pantalla completa tapa Dock y barra',p.index('completa')>p.index('barra'),' < '.join(p))
for w in(fs,b,d,f,n,e,dl): w.destroy()
esp(400); W.clear()
# hojas
m=v('madre',tam=(600,400),pos=(200,150)); clics=[]
ent=Gtk.EventBox(); ent.add_events(Gdk.EventMask.BUTTON_PRESS_MASK); ent.connect('button-press-event',lambda *a:clics.append(1)); m.add(ent); m.show_all()
o=v('otra',pos=(900,480)); 
h=v('hoja',T.DIALOG,tr=m,rol='mint-macos-hoja',deco=False,tam=(300,140),modal=False); esp(300)
def bien():
    a,c=g(m),g(h); fy=a[1]-tit; q=(fy+(a[3]+tit+pie-c[3])//2) if centrada else a[1]
    return abs((a[0]+a[2]/2)-(c[0]+c[2]/2))<=1 and abs(c[1]-q)<=1,(a,c)
ex=[int(x) for x in sh('xprop','-id',str(xid(m)),'_NET_FRAME_EXTENTS').split('=')[1].split(',')]; tit,pie=ex[2],ex[3]
r=bien(); ok('la hoja sale '+('centrada' if centrada else 'colgada del título'),*r)
sh('xdotool','windowmove',str(xid(m)),'300','220'); esp(300); r=bien(); ok('la hoja sigue a su madre',*r)
a=g(m); sh('xdotool','mousemove',str(a[0]+80),str(a[1]-tit//2)); sh('xdotool','mousedown','1'); mal=0
for i in range(12):
    sh('xdotool','mousemove_relative','--','-9','6'); esp(40); mal+=not bien()[0]
sh('xdotool','mouseup','1'); esp(300); r=bien(); ok('la sigue al arrastrar por el título (12 pasos)',r[0] and g(m)[0]!=a[0],'pasos fuera de sitio: %d'%mal)
m.resize(700,460); esp(400); r=bien(); ok('se reubica si la madre cambia de tamaño',*r)
h.resize(360,200); esp(400); r=bien(); ok('se reubica si la hoja cambia de tamaño',*r)
a=g(m); clics.clear(); sh('xdotool','mousemove',str(a[0]+20),str(a[1]+a[3]-20)); sh('xdotool','click','1'); esp(300)
ok('el clic en el contenido de la madre no llega',not clics)
ok('el foco queda en la hoja',sh('xdotool','getactivewindow')==str(xid(h)))
sh('xdotool','windowminimize',str(xid(m))); esp(500); esc='HIDDEN' in sh('xprop','-id',str(xid(h)),'_NET_WM_STATE')
sh('xdotool','windowactivate',str(xid(m))); esp(500); r=bien(); ok('minimizar y restaurar lleva y trae la hoja',esc and 'HIDDEN' not in sh('xprop','-id',str(xid(h)),'_NET_WM_STATE') and r[0])
cer=[]; m.connect('delete-event',lambda *a:(cer.append(1),True)[1])
def cerrar():
    a=g(m); fx=a[0]-ex[0]; fy=a[1]-tit
    for x in range(fx+4,fx+a[2],6):
        sh('xdotool','mousemove',str(x),str(fy+tit//2)); sh('xdotool','click','1'); esp(12)
        if cer: return True
        if g(m)!=a: a=g(m)
    return False
h.destroy(); esp(300); clics.clear(); a=g(m); sh('xdotool','mousemove',str(a[0]+20),str(a[1]+a[3]-20)); sh('xdotool','click','1'); esp(300); ok('sin hoja el clic vuelve a llegar',len(clics)>=1)
al=v('alerta',T.DIALOG,tr=m,rol='mint-macos-alerta',deco=False,tam=(200,100),modal=True); clics.clear(); sh('xdotool','mousemove',str(a[0]+20),str(a[1]+a[3]-20)); sh('xdotool','click','1'); esp(300); ok('la alerta también bloquea el clic',not clics); al.destroy()
print('%d de %d'%(sum(R),len(R)))
sys.exit(0 if all(R) else 1)
