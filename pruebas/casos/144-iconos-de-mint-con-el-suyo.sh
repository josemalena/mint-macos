# caso: los íconos de la Mac solo van a nuestras apps y forks, con nombres únicos; ningún programa de Mint pide uno de esos nombres (tema/iconos/revisar-nombres.py)
# límite: 30
prueba() {
  requiere python3
  comprobar "revisar-nombres.py contra los .desktop instalados" \
    python3 "$MINT_MACOS_REPO/tema/iconos/revisar-nombres.py"
}
