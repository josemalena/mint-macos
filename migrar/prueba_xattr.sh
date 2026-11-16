#!/usr/bin/env bash
# Prueba de migrar_xattr.py sin disco de la Mac: simula el origen con nombres «com.apple.…» (en un ext4 no se
# pueden crear) y comprueba que llegan como user.com.apple.…, que lo vacío no se copia y que no pisa.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/o/c" "$T/d/c"
for f in a c/b vacia sin; do touch "$T/o/$f" "$T/d/$f"; done
python3 -I - "$T" "$AQUI" <<'PY'
import os, plistlib, runpy, sys
T, AQUI = sys.argv[1:3]
TAGS, COM = "com.apple.metadata:_kMDItemUserTags", "com.apple.metadata:kMDItemFinderComment"
real = {"lx": os.listxattr, "gx": os.getxattr}
def origen(p):  # en el «origen» los user.com.apple.* se ven como com.apple.*
    return p.startswith(T + "/o")
def lx(p, *a, **k):
    n = real["lx"](p, *a, **k)
    return [x[5:] if origen(p) and x.startswith("user.com.apple.") else x for x in n]
def gx(p, n, *a, **k):
    return real["gx"](p, ("user." + n) if origen(p) and n.startswith("com.apple.") else n, *a, **k)
os.listxattr, os.getxattr = lx, gx
def poner(p, n, v):
    os.setxattr(p, "user." + n, plistlib.dumps(v, fmt=plistlib.FMT_BINARY))
poner(T + "/o/a", TAGS, ["Orange\n7"])
poner(T + "/o/c/b", COM, "hola")
poner(T + "/o/vacia", TAGS, [])
os.setxattr(T + "/o/sin", "user.com.apple.quarantine", b"0083;x")
poner(T + "/d/a", TAGS, ["Red\n6"])  # ya tenía: no se pisa
sys.argv = ["x", T + "/o", T + "/d"]
try:
    runpy.run_path(AQUI + "/migrar_xattr.py", run_name="__main__")
except SystemExit as e:
    assert e.code == 0, e.code
# Una caída del montaje a mitad de camino (ENOTCONN en c/b): sale con 1 y --desde sigue sin repetir lo hecho
import errno, io, contextlib
os.removexattr(T + "/d/c/b", "user." + COM)
caida = [True]
def lx2(p, *a, **k):
    if caida[0] and p.endswith("/o/c/b"):
        raise OSError(errno.ENOTCONN, "Transport endpoint is not connected")
    return lx(p, *a, **k)
os.listxattr = lx2
buf = io.StringIO()
try:
    with contextlib.redirect_stdout(buf):
        runpy.run_path(AQUI + "/migrar_xattr.py", run_name="__main__")
except SystemExit as e:
    assert e.code == 1, e.code
assert "--desde c" in buf.getvalue(), buf.getvalue()
caida[0] = False
sys.argv = ["x", T + "/o", T + "/d", "--desde", "c"]
try:
    runpy.run_path(AQUI + "/migrar_xattr.py", run_name="__main__")
except SystemExit as e:
    assert e.code == 0, e.code
def val(p, n):
    try:
        return plistlib.loads(real["gx"](p, "user." + n))
    except OSError:
        return None
assert val(T + "/d/a", TAGS) == ["Red\n6"], "pisó lo que ya había"
assert val(T + "/d/c/b", COM) == "hola", "no copió el comentario"
assert val(T + "/d/vacia", TAGS) is None, "copió una etiqueta vacía"
assert not any("quarantine" in x for x in real["lx"](T + "/d/sin")), "copió la cuarentena"
print("ok: migrar_xattr.py")
PY
