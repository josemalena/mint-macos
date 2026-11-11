//! Las tarjetas de red PCI del equipo: Wi-Fi (clase 0x0280) y Ethernet (0x0200), con su
//! vendor:device, el nombre de pci.ids y el driver que las tiene, si ya hay uno.
//!
//! Lo pidió el instalador de sapOS (install-sapos/calamares/guiones/drivers-mac.sh,
//! 11-11-2026): el driver del Wi-Fi Broadcom de las Mac (bcmwl) se instala solo donde hay
//! uno, y este es el único programa que lee lspci/sys (regla de José del 18-10-2026).
//! Lo de USB (un Wi-Fi de memoria) no está: las Mac de sapOS lo traen en PCI.

use std::fs;
use std::path::Path;

pub struct Red {
    pub pci: String,
    /// "wifi", "ethernet" u "otra" (las demás subclases de 0x02).
    pub clase: &'static str,
    pub fabricante: Option<String>,
    pub modelo: Option<String>,
    pub driver: Option<String>,
}

fn hex(p: &Path) -> Option<String> {
    let t = fs::read_to_string(p).ok()?;
    let t = t.trim().trim_start_matches("0x").to_ascii_lowercase();
    (!t.is_empty()).then_some(t)
}

pub fn leer(raiz: &Path) -> Vec<Red> {
    let ids = ["usr/share/misc/pci.ids", "usr/share/hwdata/pci.ids"]
        .iter()
        .find_map(|r| fs::read_to_string(raiz.join(r)).ok())
        .unwrap_or_default();
    let Ok(dir) = fs::read_dir(raiz.join("sys/bus/pci/devices")) else { return Vec::new() };
    let mut v: Vec<(String, Red)> = Vec::new();
    for e in dir.flatten() {
        let d = e.path();
        let Some(clase) = hex(&d.join("class")) else { continue };
        if !clase.starts_with("02") {
            continue;
        }
        let (Some(ven), Some(dev)) = (hex(&d.join("vendor")), hex(&d.join("device"))) else { continue };
        let (fabricante, modelo) = crate::graficos::nombres(&ids, &ven, &dev);
        let driver = fs::read_link(d.join("driver")).ok().and_then(|p| p.file_name().map(|n| n.to_string_lossy().into_owned()));
        let clase = match &clase[..4] {
            "0280" => "wifi",
            "0200" => "ethernet",
            _ => "otra",
        };
        v.push((e.file_name().to_string_lossy().into_owned(), Red { pci: format!("{ven}:{dev}"), clase, fabricante, modelo, driver }));
    }
    v.sort_by(|a, b| a.0.cmp(&b.0));
    v.into_iter().map(|(_, r)| r).collect()
}

#[cfg(test)]
mod pruebas {
    use super::*;

    #[test]
    fn el_wifi_y_la_ethernet_de_sys() {
        let t = std::env::temp_dir().join(format!("equipo-red-{}", std::process::id()));
        let _ = fs::remove_dir_all(&t);
        let poner = |dir: &str, clase: &str, ven: &str, dev: &str, driver: Option<&str>| {
            let d = t.join("sys/bus/pci/devices").join(dir);
            fs::create_dir_all(&d).unwrap();
            fs::write(d.join("class"), clase).unwrap();
            fs::write(d.join("vendor"), ven).unwrap();
            fs::write(d.join("device"), dev).unwrap();
            if let Some(n) = driver {
                let destino = t.join("sys/bus/pci/drivers").join(n);
                fs::create_dir_all(&destino).unwrap();
                std::os::unix::fs::symlink(&destino, d.join("driver")).unwrap();
            }
        };
        // La MacBook5,1: el BCM4322 sin driver todavía, la nForce de Ethernet y la GPU (que no cuenta).
        poner("0000:04:00.0", "0x028000\n", "0x14e4\n", "0x432b\n", None);
        poner("0000:00:0a.0", "0x020000\n", "0x10de\n", "0x0ab0\n", Some("forcedeth"));
        poner("0000:02:00.0", "0x030000\n", "0x10de\n", "0x0863\n", Some("nouveau"));
        fs::create_dir_all(t.join("usr/share/misc")).unwrap();
        fs::write(t.join("usr/share/misc/pci.ids"), "14e4  Broadcom Inc. and subsidiaries\n\t432b  BCM4322 802.11a/b/g/n Wireless LAN Controller\n10de  NVIDIA Corporation\n").unwrap();
        let r = leer(&t);
        assert_eq!(r.iter().map(|x| (x.pci.as_str(), x.clase, x.driver.as_deref())).collect::<Vec<_>>(), [("10de:0ab0", "ethernet", Some("forcedeth")), ("14e4:432b", "wifi", None)]);
        assert_eq!(r[1].modelo.as_deref(), Some("BCM4322 802.11a/b/g/n Wireless LAN Controller"));
        fs::remove_dir_all(&t).unwrap();
    }
}
