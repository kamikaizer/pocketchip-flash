#!/bin/bash
# Se ejecuta EN el PocketCHIP (como usuario chip) después de flashear.
# Uso: bash configurar.sh "<SSID>" "<clave wifi>" ["<clave pública ssh>"]
set -u
SSID="${1:-}"; WIFIPASS="${2:-}"; PUBKEY="${3:-}"
SUDOPASS="${CHIP_PASS:-chip}"
S() { echo "$SUDOPASS" | sudo -S -p '' "$@"; }
log() { echo; echo "== $* =="; }

log "1. Arreglar rc.local (regeneraba las claves SSH en cada arranque)"
# El script de primer arranque de NTC usa [[ ]] con /bin/sh y nunca se borra.
if [[ -f /etc/rc.local.orig ]]; then
  S cp /etc/rc.local /etc/rc.local.ntc-firstboot
  S mv -f /etc/rc.local.orig /etc/rc.local
fi
head -1 /etc/rc.local

log "2. WiFi"
if [[ -n "$SSID" ]]; then
  S nmcli dev wifi rescan 2>/dev/null; sleep 3
  S nmcli dev wifi connect "$SSID" password "$WIFIPASS" ifname wlan0
  # NetworkManager 0.9 a veces no instala la ruta por defecto en el primer intento
  sleep 3; ip route | grep -q default || { S nmcli con up "$SSID"; sleep 4; }
  ip route | grep default
  ping -c1 -W3 8.8.8.8 >/dev/null && echo "Internet OK" || echo "AVISO: sin internet"
fi

log "3. apt -> archive.debian.org (los repos de jessie y NTC ya no existen)"
S cp -n /etc/apt/sources.list /etc/apt/sources.list.orig
echo "deb http://archive.debian.org/debian/ jessie main contrib non-free" | S tee /etc/apt/sources.list >/dev/null
echo 'Acquire::Check-Valid-Until "false";' | S tee /etc/apt/apt.conf.d/99archive >/dev/null
S apt-get update 2>&1 | tail -1
# La clave del archivo de jessie venció en 2020: la firma es auténtica pero apt
# no puede validarla por fecha, de ahí --force-yes.
APT="apt-get install -y --force-yes"

log "4. SSH"
S $APT openssh-server xinput imagemagick 2>&1 | tail -1
if [[ -n "$PUBKEY" ]]; then
  mkdir -p ~/.ssh && chmod 700 ~/.ssh
  grep -qF "$PUBKEY" ~/.ssh/authorized_keys 2>/dev/null || echo "$PUBKEY" >> ~/.ssh/authorized_keys
  chmod 600 ~/.ssh/authorized_keys
fi
cat /etc/ssh/ssh_host_ed25519_key.pub

log "5. IP fija por USB (192.168.82.1)"
S nmcli con mod usb0_linklocal ipv4.method manual ipv4.addresses 192.168.82.1/24 ipv4.never-default yes
S nmcli con up usb0_linklocal >/dev/null
ip -4 -o addr show usb0

log "6. Calibración de la pantalla táctil (ejes invertidos de fábrica)"
S mkdir -p /etc/X11/xorg.conf.d
S tee /etc/X11/xorg.conf.d/99-calibration.conf >/dev/null <<'EOF'
Section "InputClass"
	Identifier	"calibration"
	MatchProduct	"1c25000.rtp"
	Option	"Calibration"	"3951 -14 3537 235"
	Option	"SwapAxes"	"0"
EndSection
EOF
export DISPLAY=:0 XAUTHORITY=/home/chip/.Xauthority
xinput set-prop "1c25000.rtp" "Evdev Axis Calibration" 3951 -14 3537 235 2>/dev/null \
  && echo "Calibración aplicada en la sesión actual"

log "7. Interfaz más chica (DPI 72, fuentes 8, panel 20)"
for _ in $(seq 90); do SES=$(pgrep -u chip xfce4-session | head -1); [[ -n "$SES" ]] && break; sleep 1; done
if [[ -n "$SES" ]]; then
  export $(tr '\0' '\n' < /proc/$SES/environ | grep DBUS_SESSION_BUS_ADDRESS)
  X=xfconf-query
  $X -c xsettings -p /Xft/DPI -n -t int -s 72
  $X -c xsettings -p /Gtk/FontName -s "Sans 8"
  $X -c xsettings -p /Gtk/MonospaceFontName -n -t string -s "Monospace 8"
  $X -c xsettings -p /Gtk/IconSizes -n -t string -s "gtk-menu=12,12:gtk-button=12,12:gtk-small-toolbar=12,12:gtk-large-toolbar=16,16:gtk-dialog=24,24"
  $X -c xsettings -p /Gtk/ToolbarIconSize -n -t int -s 1
  $X -c xfwm4 -p /general/title_font -s "Sans Bold 7"
  $X -c xfce4-panel -p /panels/panel-1/size -s 20
  $X -c xfce4-desktop -p /desktop-icons/icon-size -s 22
  $X -c xfce4-desktop -p /desktop-icons/font-size -n -t double -s 7
  echo "Interfaz ajustada"
else
  echo "AVISO: no hay sesión XFCE abierta; vuelve a correr este script con el escritorio iniciado"
fi

log "Listo"
