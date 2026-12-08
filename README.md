# pocketchip-flash 2026

Revive tu **PocketCHIP** con un solo comando. El script lo flashea con **Debian Desktop (XFCE)** y lo deja listo para usar:

- ✅ Pantalla y teclado del PocketCHIP funcionando.
- ✅ Pantalla táctil calibrada (de fábrica viene invertida).
- ✅ WiFi conectado e internet funcionando.
- ✅ `apt` funcionando de nuevo con archive.debian.org.
- ✅ SSH por USB con tu clave.
- ✅ Interfaz ajustada a la pantalla de 480×272.

Funciona desde cualquier Linux moderno con `apt` (Ubuntu, Debian, Mint…). Probado desde Ubuntu 26.04.

> ⚠️ **Flashear borra todo el contenido del PocketCHIP.** Respalda lo que quieras conservar antes de empezar.

---

## 🚀 Uso rápido

```bash
git clone https://github.com/kamikaizer/pocketchip-flash.git
cd pocketchip-flash
./pocketchip.sh
```

Si no tienes `git`, también puedes descargar el ZIP: botón verde **Code → Download ZIP**. Lo descomprimes, abres una terminal en la carpeta y ejecutas `./pocketchip.sh`.

El script te guía en cada paso. Solo tienes que hacer tres cosas físicas: **poner el puente FEL**, **quitarlo** y **escribir tu WiFi**.

---

## 📋 Paso a paso

### Lo que necesitas

- Un PocketCHIP con la batería cargada o conectado a la corriente.
- Un cable micro-USB **de datos**, no uno que solo carga.
- Un cable o clip para unir dos pines (el puente FEL).
- Un PC con Linux e internet. La imagen pesa unos 1 GB.

### Paso 1: Ejecutar el script

```bash
./pocketchip.sh
```

El script instala lo que falte en tu PC: `sunxi-tools`, `fastboot`, `u-boot-tools` y `python3-serial`, además de las reglas USB. **Te va a pedir tu clave de sudo** solo esta vez.

Después descarga la imagen `stable-gui-b149` desde [archive.org](https://archive.org/details/C.h.i.p.FlashCollection) y comprueba su checksum SHA256.

### Paso 2: Poner el PocketCHIP en modo FEL

Cuando el script diga **"Esperando el CHIP en modo FEL"**:

1. **Apaga** el PocketCHIP y desconéctalo del PC.
2. En el header de pines de la parte superior, **une el pin `FEL` con un pin `GND`** usando un cable o clip. Los nombres están impresos junto a los pines.
3. **Conecta el micro-USB** del CHIP al PC. Si falla, prueba con un puerto USB 2.0.

El script lo detecta solo y empieza a flashear. Tarda **unos 6 minutos**: detecta la memoria y graba 24 bloques. Al final dice `FLASH VERIFICATION COMPLETE`.

> No desconectes nada mientras flashea.

### Paso 3: Primer arranque

Cuando el script diga **"Flasheo terminado"**:

1. Desconecta el USB y **quita el puente FEL–GND**.
2. Vuelve a conectar el micro-USB y **enciende** el PocketCHIP.
3. Espera a que aparezca el **escritorio XFCE** (1 o 2 minutos) y presiona **Enter** en el script.

### Paso 4: Configuración automática

El script se conecta al chip por la consola serie del cable USB y te pide:

- **Nombre de tu red WiFi**: ojo con las mayúsculas, `MiRed` no es lo mismo que `mired`.
- **Clave del WiFi**: no se muestra mientras la escribes.

Después configura todo solo en unos minutos:

| Qué hace | Por qué |
| :--- | :--- |
| Corrige `/etc/rc.local` | El script de primer arranque de fábrica tiene un error y **regeneraba las claves SSH en cada reinicio**. |
| Conecta el WiFi | Si la ruta a internet no se instala al primer intento, reactiva la conexión. |
| Apunta `apt` a archive.debian.org | Los repositorios de Debian jessie y de Next Thing Co. ya no existen. |
| Instala SSH y copia tu clave | Para entrar sin contraseña desde tu PC. |
| Fija la IP USB `192.168.82.1` | En el PC queda `192.168.82.2`, así que siempre sabes dónde está el chip. |
| Calibra la pantalla táctil | De fábrica los dos ejes vienen invertidos. |
| Achica la interfaz | DPI 72, fuentes de 8 pt, panel de 20 px e iconos más pequeños. |

### Paso 5: ¡Listo!

```bash
ssh chip@192.168.82.1
```

Usuario `chip`, clave `chip`. **Cámbiala** en el chip con `passwd`.

---

## ⚙️ Opciones

```bash
./pocketchip.sh                       # todo: preparar PC + flashear + configurar
./pocketchip.sh --solo-flash          # solo flashear
./pocketchip.sh --solo-config         # solo configurar un chip ya flasheado
./pocketchip.sh --imagen pocketchip   # imagen PocketCHIP original (launcher pocket-home)
./pocketchip.sh --imagen server       # Debian sin escritorio
```

---

## 🛠️ Problemas comunes

| Síntoma | Solución |
| :--- | :--- |
| Se queda en "Esperando el CHIP en modo FEL" | Revisa el puente FEL–GND. Usa un cable micro-USB de datos y prueba otro puerto USB 2.0. |
| `waiting for fastboot...TIMEOUT` | Desconecta, vuelve a poner el puente FEL y ejecuta de nuevo `./pocketchip.sh --solo-flash`. |
| Al reiniciar vuelve al modo FEL | Te faltó quitar el puente FEL–GND. |
| La pantalla queda negra | Se flasheó con `chip-update-firmware.sh -g`, que fuerza salida de TV. Vuelve a flashear con este script, que usa `-p`. |
| El puntero sigue desplazado | Cada pantalla táctil es un poco distinta. Recalibra en el chip con `sudo apt-get install --force-yes xinput-calibrator`, luego `xinput_calibrator --output-type xorg.conf.d`, y copia los valores a `/etc/X11/xorg.conf.d/99-calibration.conf`. |
| No hay internet aunque el WiFi conecte | En el chip: `sudo nmcli con up "<tu red>"`. |
| `KEYEXPIRED 1587841717` al usar `apt` | Es normal: la clave del archivo de jessie venció en 2020. Instala con `apt-get install --force-yes`. |
| SSH avisa que el cifrado es débil | El chip trae OpenSSH 6.7. Agrega `WarnWeakCrypto no` para ese host en `~/.ssh/config`. |
| No aparece `/dev/ttyACM0` | El chip todavía no termina de arrancar, o el cable solo carga y no transmite datos. |

---

## 📁 Qué hay en el repo

| Ruta | Para qué sirve |
| :--- | :--- |
| `pocketchip.sh` | El script principal: hace todo. |
| `CHIP-tools/` | Scripts oficiales de flasheo de Next Thing Co. (MIT), parcheados para el `fastboot` actual. |
| `post-flash/configurar.sh` | Lo que se ejecuta dentro del chip. |
| `post-flash/serial.py` | Ejecuta comandos o copia archivos al chip por la consola serie USB. |
| `udev/99-pocketchip.rules` | Permisos USB para flashear sin `sudo`. |

Las imágenes se descargan en `images/` y no se suben al repo porque pesan más de 1 GB.

### Detalles técnicos

- **¿Por qué `-p` y no `-g`?** La opción GUI de `chip-update-firmware.sh` configura u-boot con `video-mode=composite-ntsc`, pensado para un CHIP suelto conectado a la TV. Este repo graba el sistema Desktop con el **entorno de arranque de PocketCHIP** (`-p -L images/stable-gui-b149`). Así u-boot detecta la pantalla LCD y el teclado por el DIP.
- **Parche de fastboot:** el `fastboot` actual no acepta `-i 0x1f3a -u`, así que se quitaron esas opciones de `common.sh`, `chip-flash` y `chip-fel-flash.sh`.

---

## Créditos

- `CHIP-tools`: © 2016 Next Thing Co., licencia MIT (ver `CHIP-tools/LICENSE`).
- Imágenes: [C.H.I.P. Flash Collection](https://archive.org/details/C.h.i.p.FlashCollection) en Internet Archive.
- Referencias: [How to Flash C.H.I.P Offline](https://yoursunny.com/t/2018/CHIP-flash-offline/) y [CHIP flashing guide](https://gist.github.com/verticalgrain/deae2821213a891747e08e2d6492808a), incluida la corrección de fastboot de sus comentarios.
