//! mint-macos-version: la versión de macOS escogida y la de esta sesión (perfiles/ESQUEMA.md).
//!
//!     mint-macos-version                 la activa y la escogida
//!     mint-macos-version --lista         las que tienen perfil en esta máquina
//!     mint-macos-version --poner ID      escoge una y la aplica al momento
//!     mint-macos-version --aplicar       la escogida pasa a activa (lo corre el arranque de la sesión)
//!
//! Reemplaza al comando de perfiles/macos_version.py con los mismos argumentos y la misma salida (la leen
//! System Preferences ▸ General, escritorio/primera-sesion.sh y migrar). Existe por la velocidad de la entrada
//! (Planner, 16-11-2026): en la MacBook5,1 cada arranque de Python cuesta ~0,1 s de CPU y 12 MB, y la entrada
//! arrancaba tres solo para esto. macos_version.py se queda como módulo para las piezas en Python.
//!
//! Lo de la sesión que sigue a la versión (la altura de la barra de Cinnamon) lo sigue haciendo
//! perfiles/aplicar-version.sh, y solo en Cinnamon: en Xfce esa barra no existe. Al volver a entrar a Cinnamon,
//! --aplicar lo pone al día.
//!
//! Diferencia con el Python: en --lista, las partes que faltan salen en orden alfabético (serde_json sin
//! preserve_order); General corta la línea antes de «  (falta», así que no se ve.

use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};
use std::time::{Duration, Instant};

use serde_json::{Map, Value};

const POR_DEFECTO: &str = "catalina-10.15";

const USO: &str = "uso: mint-macos-version [--lista | --poner ID | --aplicar]
    mint-macos-version                 la activa y la escogida
    mint-macos-version --lista         las que tienen perfil en esta máquina
    mint-macos-version --poner ID      escoge una y la aplica al momento
    mint-macos-version --aplicar       la escogida pasa a activa (lo corre el arranque de la sesión)";

/// Una variable de entorno si está y no está vacía (como el «or» del Python).
fn var(n: &str) -> Option<String> {
    std::env::var(n).ok().filter(|v| !v.is_empty())
}

fn casa() -> PathBuf {
    PathBuf::from(var("HOME").unwrap_or_else(|| "/".into()))
}

/// Los de esta cuenta (perfiles/instalar.sh) o, si no tiene, los del sistema: en sapOS las cuentas nuevas no
/// generan los suyos.
fn perfiles() -> PathBuf {
    let propios = casa().join(".local/share/mint-macos/macos");
    if propios.is_dir() { propios } else { PathBuf::from("/usr/local/share/mint-macos/macos") }
}

fn escogida_ruta() -> PathBuf {
    var("XDG_CONFIG_HOME").map(PathBuf::from).unwrap_or_else(|| casa().join(".config")).join("mint-macos/macos.json")
}

fn activa_ruta() -> PathBuf {
    PathBuf::from(var("XDG_RUNTIME_DIR").unwrap_or_else(|| "/tmp".into())).join("mint-macos/macos.json")
}

/// El JSON de un archivo, si se puede leer y es un objeto.
fn leer(ruta: &Path) -> Option<Map<String, Value>> {
    match serde_json::from_str(&fs::read_to_string(ruta).ok()?).ok()? {
        Value::Object(m) => Some(m),
        _ => None,
    }
}

fn version_de(ruta: &Path) -> Option<String> {
    leer(ruta)?.get("version")?.as_str().filter(|v| !v.is_empty()).map(String::from)
}

fn escogida() -> String {
    version_de(&escogida_ruta()).unwrap_or_else(|| POR_DEFECTO.into())
}

fn activa() -> String {
    version_de(&activa_ruta()).unwrap_or_else(escogida)
}

fn texto(v: &Map<String, Value>, clave: &str) -> String {
    match v.get(clave) {
        Some(Value::String(s)) => s.clone(),
        Some(otro) => otro.to_string(),
        None => String::new(),
    }
}

/// Las versiones con perfil generado aquí, de la más vieja a la más nueva.
fn disponibles() -> Vec<Map<String, Value>> {
    let mut dirs: Vec<PathBuf> = fs::read_dir(perfiles())
        .map(|l| l.filter_map(|e| e.ok().map(|e| e.path())).collect())
        .unwrap_or_default();
    dirs.sort();
    let mut out: Vec<Map<String, Value>> =
        dirs.iter().filter_map(|d| leer(&d.join("version.json"))).filter(|v| !v.is_empty()).collect();
    // Como el Python: cada parte del número, entera si son solo dígitos; si no, 0.
    let clave = |v: &Map<String, Value>| -> Vec<u64> {
        let n = v.get("numero").and_then(Value::as_str).unwrap_or("0");
        n.split('.').map(|x| if !x.is_empty() && x.bytes().all(|b| b.is_ascii_digit()) { x.parse().unwrap_or(0) } else { 0 }).collect()
    };
    out.sort_by_key(clave);
    out
}

/// Escribe {"version": …} de una vez (archivo temporal y rename), para que quien lo lea no vea uno a medias.
fn escribir_version(ruta: &Path, version: &str) -> std::io::Result<()> {
    let tmp = ruta.with_extension("json.tmp");
    let mut f = fs::File::create(&tmp)?;
    f.write_all(serde_json::json!({ "version": version }).to_string().as_bytes())?;
    drop(f);
    fs::rename(&tmp, ruta)
}

/// perfiles/aplicar-version.sh: junto al binario (/usr/local/lib/mint-macos) o en el sitio de la imagen.
fn aplicar_version_sh() -> Option<PathBuf> {
    let junto = std::env::current_exe().ok().and_then(|e| e.parent().map(|d| d.join("perfiles/aplicar-version.sh")));
    junto.into_iter().chain([PathBuf::from("/usr/local/lib/mint-macos/perfiles/aplicar-version.sh")]).find(|p| p.is_file())
}

/// La altura de la barra de Cinnamon, solo en Cinnamon (o si no se sabe en qué escritorio estamos), con el mismo
/// límite de 20 s del Python y sin hacer fallar el arranque si algo sale mal.
fn aplicar_sesion() {
    if let Some(e) = var("XDG_CURRENT_DESKTOP") {
        if !e.to_ascii_lowercase().contains("cinnamon") {
            return;
        }
    }
    let Some(sh) = aplicar_version_sh() else { return };
    let Ok(mut hijo) = Command::new(sh).spawn() else { return };
    let inicio = Instant::now();
    loop {
        match hijo.try_wait() {
            Ok(Some(_)) | Err(_) => return,
            Ok(None) if inicio.elapsed() > Duration::from_secs(20) => {
                let _ = hijo.kill();
                let _ = hijo.wait();
                return;
            }
            Ok(None) => std::thread::sleep(Duration::from_millis(50)),
        }
    }
}

fn aplicar() -> ExitCode {
    let ruta = activa_ruta();
    if let Some(d) = ruta.parent() {
        use std::os::unix::fs::DirBuilderExt;
        let _ = fs::DirBuilder::new().recursive(true).mode(0o700).create(d);
    }
    if let Err(e) = escribir_version(&ruta, &escogida()) {
        eprintln!("✗ {}: {e}", ruta.display());
        return ExitCode::FAILURE;
    }
    aplicar_sesion();
    ExitCode::SUCCESS
}

fn main() -> ExitCode {
    let a: Vec<String> = std::env::args().skip(1).collect();
    match a.first().map(String::as_str) {
        None => {
            println!("activa: {}\nescogida: {}", activa(), escogida());
            ExitCode::SUCCESS
        }
        Some("--lista") => {
            for v in disponibles() {
                let faltan: Vec<&String> = v
                    .get("partes")
                    .and_then(Value::as_object)
                    .map(|p| p.iter().filter(|(_, e)| e.as_str() != Some("ok")).map(|(k, _)| k).collect())
                    .unwrap_or_default();
                let falta = if faltan.is_empty() {
                    String::new()
                } else {
                    format!("  (falta: {})", faltan.iter().map(|s| s.as_str()).collect::<Vec<_>>().join(", "))
                };
                println!("{:<16} {} {}{}", texto(&v, "id"), texto(&v, "nombre"), texto(&v, "numero"), falta);
            }
            ExitCode::SUCCESS
        }
        Some("--poner") if a.len() > 1 => {
            let id = &a[1];
            if !disponibles().iter().any(|v| v.get("id").and_then(Value::as_str) == Some(id.as_str())) {
                eprintln!("✗ {id} no tiene perfil aquí (perfiles/generar.py --version {id})");
                return ExitCode::from(1);
            }
            let ruta = escogida_ruta();
            if let Some(d) = ruta.parent() {
                let _ = fs::create_dir_all(d);
            }
            if let Err(e) = escribir_version(&ruta, id) {
                eprintln!("✗ {}: {e}", ruta.display());
                return ExitCode::FAILURE;
            }
            // Al momento, como Light y Dark (José, 15-11-2026): las piezas que leen el perfil miran la fecha del
            // archivo de la versión activa y lo vuelven a leer.
            println!("Escogida {id}.");
            aplicar()
        }
        Some("--aplicar") => aplicar(),
        _ => {
            eprintln!("{USO}");
            ExitCode::from(2)
        }
    }
}
