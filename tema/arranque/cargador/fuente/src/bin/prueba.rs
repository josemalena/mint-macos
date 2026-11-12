//! Cargador «siguiente» de prueba: no hace nada y espera 40 s (para sacar una captura en QEMU).
#![no_main]
#![no_std]
use uefi::prelude::*;
#[entry]
fn main() -> Status {
    uefi::boot::stall(core::time::Duration::from_secs(40));
    Status::SUCCESS
}
