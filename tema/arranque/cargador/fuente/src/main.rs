//! sapOS: cargador EFI minimo, como el boot.efi de Apple.
//!
//! 1. Apaga el cursor de la consola de texto del firmware (es el «guion» fijo de los primeros segundos).
//! 2. Pinta la pantalla de negro y la manzana, centrada, por el framebuffer grafico (GOP).
//! 3. Teclas al encender: Shift o Esc = rescate (consola), G = GRUB. Cuenta los intentos de arranque del kernel (variable
//!    EFI SaposIntentos): con 2 o mas sin llegar a la sesion usa el kernel anterior, y con 4 o mas cae a GRUB.
//! 4. Si hay kernel en la particion EFI (\\EFI\\sapos\\vmlinuz + cmdline.txt), lo arranca directo (EFISTUB); si no, o
//!    si falla, carga y arranca el siguiente cargador (shim/GRUB) con StartImage.
//!
//! Nunca debe dejar la maquina sin arrancar: cualquier fallo en 1 y 2 se ignora, y si falla el paso 3 devuelve el
//! error para que el firmware pase a la siguiente entrada de arranque.
//!
//! La manzana NO va en el binario (es de Apple): se lee de \EFI\sapos\manzana.raw, que genera el instalador en cada
//! maquina (ancho y alto como dos u32 little-endian y despues los pixeles BGRA de 4 bytes). Si no esta, solo negro.
//! El siguiente cargador sale de \EFI\sapos\siguiente.txt (una ruta EFI en ASCII); por omision \EFI\ubuntu\shimx64.efi.
#![no_main]
#![no_std]

extern crate alloc;

use alloc::string::String;
use alloc::vec::Vec;
use uefi::prelude::*;
use uefi::proto::console::gop::{BltOp, BltPixel, GraphicsOutput};
use uefi::proto::device_path::build::{media::FilePath, DevicePathBuilder};
use uefi::proto::device_path::DevicePath;
use uefi::proto::loaded_image::LoadedImage;
use uefi::proto::media::fs::SimpleFileSystem;
use uefi::boot::{self, LoadImageSource};
use uefi::runtime::{self, VariableAttributes, VariableVendor};
use uefi::{cstr16, guid, CStr16, Guid};

const SIGUIENTE_POR_OMISION: &str = "\\EFI\\ubuntu\\shimx64.efi";

/// Lee un archivo de la misma particion de la que salio este programa.
fn leer(ruta: &CStr16) -> Option<Vec<u8>> {
    let li = boot::open_protocol_exclusive::<LoadedImage>(boot::image_handle()).ok()?;
    let dev = li.device()?;
    let fs = boot::open_protocol_exclusive::<SimpleFileSystem>(dev).ok()?;
    let mut fs = uefi::fs::FileSystem::new(fs);
    fs.read(ruta).ok()
}


/// Variable EFI propia con los intentos de arranque del kernel (el sistema la pone en 0 cuando la sesion arranca bien).
const GUID_SAPOS: Guid = guid!("5a9b5a5f-0a0a-4b1b-9d6a-53a705f0a001");
const INTENTOS: &CStr16 = cstr16!("SaposIntentos");

fn intentos() -> u8 {
    let mut b = [0u8; 1];
    match runtime::get_variable(INTENTOS, &VariableVendor(GUID_SAPOS), &mut b) {
        Ok((d, _)) if !d.is_empty() => d[0],
        _ => 0,
    }
}

fn guardar_intentos(n: u8) {
    let attr = VariableAttributes::NON_VOLATILE | VariableAttributes::BOOTSERVICE_ACCESS | VariableAttributes::RUNTIME_ACCESS;
    let _ = runtime::set_variable(INTENTOS, &VariableVendor(GUID_SAPOS), attr, &[n]);
}

#[derive(PartialEq)]
enum Tecla { Rescate, Grub, Ninguna }

/// Protocolo de teclado de Apple (AppleKeyMapAggregator; el mismo que usa boot.efi para Shift = arranque seguro).
/// Da las teclas y los modificadores que estan sostenidos AHORA, cosa que la consola de texto del EFI 1.1 no da
/// (Shift u Option solos no producen tecla). Definicion: OpenCorePkg, Include/Apple/Protocol/AppleKeyMapAggregator.h.
#[repr(C)]
#[uefi::proto::unsafe_protocol("5b213447-6e73-4901-a4f1-b864f3b7a172")]
struct AppleKeyMap {
    revision: u64,
    get_key_strokes: unsafe extern "efiapi" fn(this: *mut AppleKeyMap, modificadores: *mut u16, n: *mut usize, teclas: *mut u16) -> Status,
    contains_key_strokes: usize,
}

const MOD_SHIFT: u16 = 0x02 | 0x20; // izquierdo | derecho (bits del USB HID)
const MOD_OPTION: u16 = 0x04 | 0x40;
const MOD_COMMAND: u16 = 0x08 | 0x80;
const TECLA_ESC: u16 = 0x7029; // (pagina 7 << 12) | uso USB HID
const TECLA_G: u16 = 0x700a;
// Las unicas teclas de sapOS son G (GRUB) y Shift (rescate). ⌘R, ⌘⌥R y ⌘⌥⇧R son del firmware de Apple donde
// existen (Internet Recovery, 2011 en adelante): ahi el firmware las atrapa antes que este cargador. Con ⌘ apretada,
// este cargador arranca normal (decision de Jose, 12-11-2026).

/// Variable EFI volatil (no se escribe en la NVRAM) con lo que vio el teclado, para leerla desde Linux:
/// [protocolo encontrado, ultimo estado, modificadores vistos (OR), cuantas teclas como maximo, ultima tecla (2 bytes),
///  decision (0 ninguna, 1 rescate, 2 GRUB)].
const DIAG: &CStr16 = cstr16!("SaposTeclado");

fn guardar_diag(d: &[u8]) {
    let attr = VariableAttributes::BOOTSERVICE_ACCESS | VariableAttributes::RUNTIME_ACCESS;
    let _ = runtime::set_variable(DIAG, &VariableVendor(GUID_SAPOS), attr, d);
}

/// Mira el teclado unos 300 ms. Con el protocolo de Apple (teclas sostenidas desde el sonido de arranque):
/// Shift o Esc = rescate (consola); G = GRUB. Sin el protocolo, por la consola: Esc = rescate, G = GRUB.
fn tecla() -> Tecla {
    let mut diag = [0u8; 7];
    let km = boot::get_handle_for_protocol::<AppleKeyMap>().ok().and_then(|h| unsafe {
        boot::open_protocol::<AppleKeyMap>(
            boot::OpenProtocolParams { handle: h, agent: boot::image_handle(), controller: None },
            boot::OpenProtocolAttributes::GetProtocol,
        )
        .ok()
    });
    diag[0] = km.is_some() as u8;
    let mut r = Tecla::Ninguna;
    'mirar: for _ in 0..30 {
        if let Some(km) = km.as_ref().and_then(|k| k.get()) {
            let p = km as *const AppleKeyMap as *mut AppleKeyMap;
            let mut m: u16 = 0;
            let mut teclas = [0u16; 8];
            let mut n: usize = teclas.len();
            let st = unsafe { ((*p).get_key_strokes)(p, &mut m, &mut n, teclas.as_mut_ptr()) };
            diag[1] = st.0 as u8;
            if st == Status::SUCCESS {
                let n = n.min(teclas.len());
                diag[2] |= m as u8;
                diag[3] = diag[3].max(n as u8);
                if n > 0 { diag[4..6].copy_from_slice(&teclas[0].to_le_bytes()); }
                let tiene = |t: u16| teclas[..n].contains(&t);
                // Con ⌘ apretada no se decide nada: ⌘R, ⌘⌥R y ⌘⌥⇧R son del firmware de Apple, y ⌘⌥⇧R lleva Shift
                // (no debe abrir el rescate).
                if m & MOD_COMMAND != 0 { break 'mirar; }
                if m & MOD_SHIFT != 0 || tiene(TECLA_ESC) { r = Tecla::Rescate; break 'mirar; }
                if tiene(TECLA_G) && m & (MOD_COMMAND | MOD_OPTION) == 0 { r = Tecla::Grub; break 'mirar; }
            }
        }
        let k = uefi::system::with_stdin(|i| i.read_key().ok().flatten());
        match k {
            Some(uefi::proto::console::text::Key::Special(uefi::proto::console::text::ScanCode::ESCAPE)) => { r = Tecla::Rescate; break; }
            Some(uefi::proto::console::text::Key::Printable(c)) => {
                let c = char::from(c);
                if c == '\u{1b}' { r = Tecla::Rescate; break; }
                if c == 'g' || c == 'G' { r = Tecla::Grub; break; }
            }
            _ => {}
        }
        boot::stall(core::time::Duration::from_millis(10));
    }
    diag[6] = match r { Tecla::Ninguna => 0, Tecla::Rescate => 1, Tecla::Grub => 2 };
    guardar_diag(&diag);
    r
}

/// Marcas de tiempo (contador TSC del procesador, que empieza en 0 al encender y en el firmware no se detiene) en la
/// variable volatil SaposTiempo: entrada al cargador, despues del teclado, y justo antes de arrancar el kernel
/// (ya leido). Para medir el firmware y la lectura del kernel desde Linux; no se escribe en la NVRAM.
static mut MARCAS: [u64; 3] = [0; 3];

fn marca(i: usize) {
    unsafe {
        MARCAS[i] = core::arch::x86_64::_rdtsc();
        let m = &*core::ptr::addr_of!(MARCAS);
        let mut b = [0u8; 24];
        for (j, v) in m.iter().enumerate() { b[j * 8..j * 8 + 8].copy_from_slice(&v.to_le_bytes()); }
        let attr = VariableAttributes::BOOTSERVICE_ACCESS | VariableAttributes::RUNTIME_ACCESS;
        let _ = runtime::set_variable(cstr16!("SaposTiempo"), &VariableVendor(GUID_SAPOS), attr, &b);
    }
}

fn apagar_cursor() {
    uefi::system::with_stdout(|o| {
        let _ = o.enable_cursor(false);
        let _ = o.clear();
    });
}

fn pintar_manzana() {
    let Ok(h) = boot::get_handle_for_protocol::<GraphicsOutput>() else { return };
    let Ok(mut gop) = boot::open_protocol_exclusive::<GraphicsOutput>(h) else { return };
    let (w, hh) = gop.current_mode_info().resolution();
    let _ = gop.blt(BltOp::VideoFill { color: BltPixel::new(0, 0, 0), dest: (0, 0), dims: (w, hh) });
    let Some(datos) = leer(cstr16!("\\EFI\\sapos\\manzana.raw")) else { return };
    if datos.len() < 8 { return; }
    let iw = u32::from_le_bytes([datos[0], datos[1], datos[2], datos[3]]) as usize;
    let ih = u32::from_le_bytes([datos[4], datos[5], datos[6], datos[7]]) as usize;
    if iw == 0 || ih == 0 || iw > w || ih > hh || datos.len() < 8 + iw * ih * 4 { return; }
    let px: Vec<BltPixel> = datos[8..8 + iw * ih * 4]
        .chunks_exact(4)
        .map(|c| BltPixel::new(c[2], c[1], c[0])) // BGRA -> rojo, verde, azul
        .collect();
    let _ = gop.blt(BltOp::BufferToVideo {
        buffer: &px,
        src: uefi::proto::console::gop::BltRegion::Full,
        dest: ((w - iw) / 2, (hh - ih) / 2),
        dims: (iw, ih),
    });
}

fn ruta_siguiente() -> String {
    match leer(cstr16!("\\EFI\\sapos\\siguiente.txt")) {
        Some(b) => {
            let t = core::str::from_utf8(&b).unwrap_or("").trim();
            if t.starts_with('\\') { String::from(t) } else { String::from(SIGUIENTE_POR_OMISION) }
        }
        None => String::from(SIGUIENTE_POR_OMISION),
    }
}

/// Carga una imagen EFI de la misma particion de la que salio este programa (sin arrancarla).
fn cargar(ruta: &str) -> uefi::Result<Handle> {
    let mut u16s: Vec<u16> = ruta.encode_utf16().collect();
    u16s.push(0);
    let nombre = CStr16::from_u16_with_nul(&u16s).map_err(|_| uefi::Error::from(Status::INVALID_PARAMETER))?;
    let li = boot::open_protocol_exclusive::<LoadedImage>(boot::image_handle())?;
    let dev = li.device().ok_or(Status::NOT_FOUND)?;
    let dp = boot::open_protocol_exclusive::<DevicePath>(dev)?;
    let mut buf: Vec<u8> = Vec::new();
    let mut b = DevicePathBuilder::with_vec(&mut buf);
    for nodo in dp.node_iter() {
        b = b.push(&nodo).map_err(|_| uefi::Error::from(Status::DEVICE_ERROR))?;
    }
    let completa = b
        .push(&FilePath { path_name: nombre })
        .and_then(|b| b.finalize())
        .map_err(|_| uefi::Error::from(Status::DEVICE_ERROR))?;
    boot::load_image(
        boot::image_handle(),
        LoadImageSource::FromDevicePath { device_path: completa, boot_policy: uefi::proto::BootPolicy::ExactMatch },
    )
}

/// El siguiente cargador (shim/GRUB).
fn siguiente() -> uefi::Result {
    let img = cargar(&ruta_siguiente())?;
    boot::start_image(img)?;
    Ok(())
}

/// Arranque directo del kernel de Linux (EFISTUB), sin GRUB: \EFI\sapos\vmlinuz, con la linea de comandos de
/// \EFI\sapos\cmdline.txt (que lleva initrd=\EFI\sapos\initrd.img). Si no hay cmdline.txt, o algo falla, se sigue
/// al siguiente cargador.
fn directo(kernel: &str, cmdline: &CStr16) -> uefi::Result {
    let cmd = leer(cmdline).ok_or(uefi::Error::from(Status::NOT_FOUND))?;
    let cmd = core::str::from_utf8(&cmd).map_err(|_| uefi::Error::from(Status::INVALID_PARAMETER))?.trim();
    let mut opciones: Vec<u16> = cmd.encode_utf16().collect();
    opciones.push(0);
    let img = cargar(kernel)?;
    marca(2);
    {
        let mut li = boot::open_protocol_exclusive::<LoadedImage>(img)?;
        // SAFETY: `opciones` vive hasta que start_image devuelve (el kernel no vuelve).
        unsafe { li.set_load_options(opciones.as_ptr() as *const u8, (opciones.len() * 2) as u32) };
    }
    boot::start_image(img)?;
    Ok(())
}

#[entry]
fn main() -> Status {
    marca(0);
    apagar_cursor();
    pintar_manzana();
    let t = tecla();
    marca(1);
    if t != Tecla::Grub {
        let n = intentos();
        if t == Tecla::Rescate {
            // rescate: consola de texto, sin contar intentos
            let _ = directo("\\EFI\\sapos\\vmlinuz", cstr16!("\\EFI\\sapos\\cmdline-rescate.txt"));
        } else if n < 4 {
            if n >= 2 && leer(cstr16!("\\EFI\\sapos\\cmdline-anterior.txt")).is_some() {
                guardar_intentos(n + 1);
                let _ = directo("\\EFI\\sapos\\vmlinuz.anterior", cstr16!("\\EFI\\sapos\\cmdline-anterior.txt"));
            } else {
                guardar_intentos(n + 1);
                let _ = directo("\\EFI\\sapos\\vmlinuz", cstr16!("\\EFI\\sapos\\cmdline.txt"));
            }
        }
    }
    // GRUB: tecla G, demasiados intentos fallidos, o no habia kernel / no cargo
    match siguiente() {
        Ok(()) => Status::SUCCESS,
        Err(e) => e.status(),
    }
}
