#!/usr/bin/env bash
# El rclone de versiones.sh con nuestro parche:
#
#   ./compilar.sh SALIDA      deja el binario en SALIDA (hace falta Go)
#
# 0001-signin-init-otra-vez.patch: a veces Apple rechaza el primer paso del Sign In (signin/init, 400
# con -900007) antes de mirar la contraseña, y acepta el siguiente si lleva el scnt del rechazo.
# icloud.com lo repite solo; rclone, hasta la 1.76.1, no, y la sesión no se podía renovar
# (25-12-2026). El parche lo repite una sola vez. Cuando rclone lo traiga, esto se va.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../../versiones.sh"
salida="$(realpath -m "${1:?uso: compilar.sh SALIDA}")"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
git clone -q --depth 1 -c advice.detachedHead=false -b "$RCLONE_VERSION" https://github.com/rclone/rclone.git "$T/rclone"
cd "$T/rclone"
git apply "$AQUI"/*.patch
export CGO_ENABLED=0 GOTOOLCHAIN="${GOTOOLCHAIN:-go1.26.8}"      # el Go del rclone oficial
nice -n 19 go test -p 2 ./backend/iclouddrive/api
nice -n 19 go build -p 2 -trimpath -ldflags "-s -X github.com/rclone/rclone/fs.Version=$RCLONE_VERSION-mint1" -o "$salida" .
"$salida" version | head -1
