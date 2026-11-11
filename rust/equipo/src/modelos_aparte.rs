// A mano: los modelos que Apple ya no lista en sus páginas «Identify your … model» (las de modelos.rs) y que hacen
// falta en la casa (José, 11-11-2026: la tabla aparte, solo lo que de verdad haga falta). Si Apple vuelve a listar un
// identificador, gana la fila de modelos.rs.
//
// (identificador, nombres tal cual el título de la ficha de Apple, la ficha de Apple, la fuente del identificador).
// La ficha de Apple no dice el identificador: esa última columna es de TERCEROS, no de Apple. Se escoge una que
// también nombre la pieza de la ficha (MB466LL/A), para que se vea que es el mismo modelo.

pub const MODELOS_APARTE: &[(&str, &[&str], &str, &str)] = &[
    // Ficha 112512: «MacBook (13-inch, Aluminum, Late 2008) - Tech Specs», MB466LL/A y MB467LL/A.
    // Terceros: EveryMac, «… (Late 2008 Aluminum, MB466LL/A, MacBook5,1, A1278, 2254)»; también Low End Mac
    // (lowendmac.com/2008/aluminum-macbook-late-2008, «ID: MacBook5,1»). Visto el 11-11-2026.
    (
        "MacBook5,1",
        &["MacBook (13-inch, Aluminum, Late 2008)"],
        "https://support.apple.com/en-us/112512",
        "https://everymac.com/systems/apple/macbook/specs/macbook-core-2-duo-2.0-aluminum-13-late-2008-unibody-specs.html",
    ),
];
