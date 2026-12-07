#!/bin/bash
# pocketchip.sh — flashea y configura un PocketCHIP de principio a fin.
#
#   ./pocketchip.sh                 todo: preparar PC + flashear + configurar
#   ./pocketchip.sh --solo-flash    solo flashear
#   ./pocketchip.sh --solo-config   solo configurar un chip ya flasheado
#   ./pocketchip.sh --imagen pocketchip|server   otra imagen (por defecto: gui)
set -uo pipefail

cd "$(dirname "$(readlink -f "$0")")"
REPO=$PWD
IMAGEN=gui; HACER_FLASH=1; HACER_CONFIG=1
while (($#)); do
  case "$1" in
    --solo-flash)  HACER_CONFIG=0 ;;
    --solo-config) HACER_FLASH=0 ;;
    --imagen)      IMAGEN="${2:?falta el nombre de la imagen}"; shift ;;
    -h|--help)     sed -n '2,7p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $1"; exit 1 ;;
  esac
  shift
done

verde() { printf '\n\033[1;32m== %s ==\033[0m\n' "$*"; }
aviso() { printf '\033[1;33m%s\033[0m\n' "$*"; }
error() { printf '\033[1;31mERROR: %s\033[0m\n' "$*"; exit 1; }
pausa() { read -rp "$* [Enter para seguir] " _; }

# ------------------------------------------------------------------ PC
preparar_pc() {
  verde "1/4 Preparando el PC"
  local faltan=()
  for p in sunxi-fel:sunxi-tools fastboot:fastboot mkimage:u-boot-tools unzip:unzip curl:curl; do
    command -v "${p%%:*}" >/dev/null || faltan+=("${p##*:}")
  done
  python3 -c "import serial" 2>/dev/null || faltan+=(python3-serial)
  if ((${#faltan[@]})); then
    echo "Instalando: ${faltan[*]} (te pedirá tu clave de sudo)"
    sudo apt-get update -qq && sudo apt-get install -y "${faltan[@]}" || error "no se pudieron instalar los paquetes"
  fi
  if [[ ! -f /etc/udev/rules.d/99-pocketchip.rules ]]; then
    echo "Instalando reglas udev del CHIP"
    sudo cp udev/99-pocketchip.rules /etc/udev/rules.d/ && sudo udevadm control --reload
  fi
  echo "PC listo."
}

# ------------------------------------------------------------------ FLASH
flashear() {
  local IMG SHA
  case "$IMAGEN" in
    gui)        IMG=stable-gui-b149;        SHA=667da77bbd7e93a7a8688616ca5e4ca6d1aa25b232b83ac0b6fd64333001b006 ;;
    pocketchip) IMG=stable-pocketchip-b126; SHA="" ;;
    server)     IMG=stable-server-b149;     SHA="" ;;
    *) error "imagen desconocida: $IMAGEN (usa gui, pocketchip o server)" ;;
  esac

  verde "2/4 Descargando la imagen $IMG"
  mkdir -p images
  if [[ ! -d "images/$IMG" ]]; then
    if [[ ! -f "images/$IMG.zip" ]]; then
      curl -L --fail -C - -o "images/$IMG.zip.part" \
        "https://archive.org/download/C.h.i.p.FlashCollection/$IMG.zip" || error "falló la descarga"
      mv "images/$IMG.zip.part" "images/$IMG.zip"
    fi
    [[ -n "$SHA" ]] && { echo "$SHA  images/$IMG.zip" | sha256sum -c - || error "checksum incorrecto: borra images/$IMG.zip y reintenta"; }
    unzip -q -o "images/$IMG.zip" -d images || error "no se pudo descomprimir"
  fi
  echo "Imagen lista."

  verde "3/4 Flasheando (BORRA TODO el PocketCHIP)"
  cat <<'EOF'
  1. Apaga el PocketCHIP y desconéctalo del PC.
  2. Une con un cable o clip el pin FEL con un pin GND
     (header de pines en la parte de arriba del PocketCHIP).
  3. Conecta el micro-USB del CHIP al PC (mejor un puerto USB 2.0).
  Deja el puente FEL puesto hasta que termine.
EOF
  echo -n "Esperando el CHIP en modo FEL"
  local FEL="sunxi-fel" FASTBOOT="fastboot"
  until lsusb | grep -q "1f3a:efe8"; do echo -n "."; sleep 1; done; echo " detectado"
  if ! sunxi-fel version >/dev/null 2>&1; then
    aviso "Sin permiso USB directo: se usará sudo."
    FEL="sudo sunxi-fel"; FASTBOOT="sudo fastboot"; sudo -v
  fi
  # -p: entorno de arranque PocketCHIP (LCD + teclado). Con -g la pantalla queda negra.
  (cd CHIP-tools && FEL="$FEL" FASTBOOT="$FASTBOOT" SNIB=true \
     ./chip-update-firmware.sh -p -r -L "../images/$IMG") 2>&1 | tee flash.log
  grep -q "FLASH VERIFICATION COMPLETE" flash.log || error "el flasheo falló (mira flash.log y el README)"

  verde "Flasheo terminado"
  echo "  1. Desconecta el USB y QUITA el puente FEL-GND."
  echo "  2. Vuelve a conectar el micro-USB y enciende el PocketCHIP."
  echo "  3. Espera a que aparezca el escritorio (1-2 minutos)."
  pausa "Cuando veas el escritorio en el PocketCHIP,"
}

# ------------------------------------------------------------------ CONFIG
configurar() {
  verde "4/4 Configurando el PocketCHIP"
  echo -n "Esperando la consola serie USB"
  for _ in $(seq 180); do [[ -e /dev/ttyACM0 ]] && break; echo -n "."; sleep 1; done
  [[ -e /dev/ttyACM0 ]] || error "no aparece /dev/ttyACM0 (¿está encendido y conectado por USB?)"
  echo " OK"
  local PY="python3"
  [[ -w /dev/ttyACM0 ]] || { aviso "Sin permiso sobre /dev/ttyACM0: se usará sudo."; PY="sudo python3"; }

  local SSID WIFIPASS PUB
  read -rp "Nombre de la red WiFi (Enter para omitir): " SSID
  [[ -n "$SSID" ]] && read -rsp "Clave de \"$SSID\": " WIFIPASS && echo
  [[ -f ~/.ssh/id_ed25519.pub ]] || ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
  PUB=$(cat ~/.ssh/id_ed25519.pub)

  echo "Copiando el script de configuración por la consola serie..."
  $PY post-flash/serial.py push post-flash/configurar.sh /home/chip/configurar.sh >/dev/null
  echo "Configurando (WiFi, apt, SSH, táctil, interfaz). Tarda unos minutos..."
  $PY post-flash/serial.py run \
    "bash /home/chip/configurar.sh '${SSID:-}' '${WIFIPASS:-}' '$PUB' 2>&1 | tail -60" 900 | tee config.log

  # red USB en el PC: 192.168.82.2 <-> chip 192.168.82.1
  if command -v nmcli >/dev/null && ! nmcli -t -f NAME con show | grep -qx pocketchip-usb; then
    nmcli con add type ethernet con-name pocketchip-usb match.driver cdc_ether \
      ipv4.method manual ipv4.addresses 192.168.82.2/24 ipv4.never-default yes ipv6.method ignore >/dev/null \
      && nmcli con up pocketchip-usb >/dev/null 2>&1 || aviso "No se pudo crear la red USB en el PC (ver README)."
  fi
  # la clave del chip llegó por el cable serie: se registra como confiable
  local HOSTKEY
  HOSTKEY=$(grep -o "ssh-ed25519 [A-Za-z0-9+/=]*" config.log | tail -1)
  if [[ -n "$HOSTKEY" ]]; then
    ssh-keygen -R 192.168.82.1 >/dev/null 2>&1
    echo "192.168.82.1 $HOSTKEY" >> ~/.ssh/known_hosts
  fi

  verde "¡Listo!"
  echo "  Entra al PocketCHIP con:  ssh chip@192.168.82.1   (usuario chip / clave chip)"
  aviso "  Cambia la clave por defecto en el chip con:  passwd"
}

((HACER_FLASH || HACER_CONFIG)) && preparar_pc
((HACER_FLASH)) && flashear
((HACER_CONFIG)) && configurar
