#!/usr/bin/env python3
"""Ejecuta comandos en el PocketCHIP por la consola serie USB (/dev/ttyACM0).

Uso:
  serial.py run "comando" [segundos]   ejecuta un comando y muestra la salida
  serial.py push archivo_local ruta    copia un archivo (base64 por la consola)

Inicia sesión sola con chip/chip si hace falta. Requiere pyserial
(sudo apt install python3-serial) y estar en el grupo dialout.
"""
import base64
import os
import sys
import time

import serial

PORT = os.environ.get("CHIP_SERIAL", "/dev/ttyACM0")
USER = os.environ.get("CHIP_USER", "chip")
PASS = os.environ.get("CHIP_PASS", "chip")
MARK = "__FIN__"


def open_console():
    s = serial.Serial(PORT, 115200, timeout=0.5)
    s.write(b"\x03\r")
    out = read(s, 1.5)
    if "login:" in out:
        s.write(USER.encode() + b"\r")
        read(s, 1.5)
        s.write(PASS.encode() + b"\r")
        read(s, 3)
    elif "assword" in out:
        s.write(PASS.encode() + b"\r")
        read(s, 3)
    s.write(b"stty -echo cols 200\r")
    read(s, 1)
    return s


def read(s, secs, stop=None):
    end, out = time.time() + secs, b""
    while time.time() < end:
        out += s.read(4096)
        if stop and stop.encode() in out:
            break
    return out.decode(errors="replace")


def run(s, cmd, secs=30):
    # el marcador se arma en el chip para no confundirlo con el eco del comando
    s.write(cmd.encode() + b'; echo __FI""N__\r')
    out = read(s, secs, MARK)
    return out.split(MARK)[0]


def push(s, local, remote):
    data = base64.b64encode(open(local, "rb").read()).decode()
    run(s, f": > {remote}.b64", 5)
    for i in range(0, len(data), 512):
        run(s, f"echo {data[i:i + 512]} >> {remote}.b64", 5)
    print(run(s, f"base64 -d {remote}.b64 > {remote} && rm {remote}.b64 && ls -l {remote}", 10))


if __name__ == "__main__":
    if len(sys.argv) < 3 or sys.argv[1] not in ("run", "push"):
        print(__doc__)
        sys.exit(1)
    con = open_console()
    if sys.argv[1] == "run":
        print(run(con, sys.argv[2], float(sys.argv[3]) if len(sys.argv) > 3 else 30))
    else:
        push(con, sys.argv[2], sys.argv[3])
