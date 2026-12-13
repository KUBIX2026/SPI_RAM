# Integración de la SPI-RAM en la consola KUBIX

Esta carpeta reúne todo lo necesario para que la consola
[KUBIX](https://github.com/KUBIX2026/KUBIX) use la SPI-RAM de este repositorio
(4 × APS6404L de 8 MB con decodificador SN74HCS138) como **RAM principal del
procesador** en la Tang Nano 9K, en lugar de la BRAM interna de 8 KB.

Está escrita para alguien que no participó en el diseño del controlador: cada
paso dice qué archivo tocar, qué agregar y cómo comprobar que quedó bien.

---

## 1. Qué se integra y cómo funciona

**Para el software, la SPI-RAM es memoria normal.** Los programas no llaman
funciones de ningún driver. Una variable global, un arreglo o la pila van a la
SPI-RAM automáticamente, igual que antes iban a la BRAM:

1. El **compilador** convierte `int puntaje = 0;` en instrucciones `lw`/`sw` a
   una dirección.
2. El **script de enlazado** (`firmware/CRT/spiflash_testbench.ld`) pone el
   código en la flash (`0x00820000`) y las variables y la pila en la RAM
   (`0x00000000`, 128 KB).
3. El **SoC** (`rtl/SOC.v`) manda los accesos a esas direcciones al módulo
   `spiram_mem`, que los convierte en tramas Quad-SPI hacia las memorias y
   detiene a la CPU (con `busy`) mientras tanto.

```
 CPU FemtoRV32 ── lw/sw/sb/sh ──► spiram_mem ──► spiram_ctrl ──► SN74HCS138 + 4 × APS6404L
 (código en la flash)              (adaptador)    (controlador)
```

El driver en C de este repositorio (`firmware/hwspiram.c`) **no se usa en
KUBIX**: sirve para la otra forma de integrarla, como periférico con registros
(repo del curso, `0x00410000`).

### Por qué hay un adaptador (`spiram_mem.v`)

El controlador (`spiram_ctrl`) cumple su interfaz de caja negra: `cs`, `rd`,
`wr`, `addr[24:0]`, `wdata`, `rdata`, `rbusy`, `wbusy`. Casi todas esas señales
corresponden una a una con el bus de la CPU. Hay dos diferencias, y el
adaptador cubre ambas:

| La CPU… | El controlador… | El adaptador… |
|---|---|---|
| escribe 1, 2 o 4 bytes (`sb`, `sh`, `sw`) según `mem_wmask` | escribe siempre palabras de 32 bits (no tiene `wmask`) | hace los `sb`/`sh` como lectura de la palabra, mezcla de los bytes y escritura |
| pide con un pulso de **un ciclo** y empieza a usar la pila en microsegundos | solo toma peticiones en reposo, y no durante su inicialización (~165 µs) | guarda la petición y la entrega cuando el controlador está libre |

Es el mismo papel que cumplen `perip_uart.v`, `perip_nes.v` y los demás
`perip_*` de KUBIX entre el bus y su núcleo. El controlador no se modifica.

### Mapa de memoria (con `-DSPIRAM`)

| Dirección | Qué es |
|---|---|
| `0x000000`–`0x3FFFFF` | RAM (SPI-RAM, memoria 0). El `.ld` de KUBIX usa `0x000000`–`0x01FFFF` (128 KB); la pila empieza en `0x020000` y crece hacia abajo. |
| `0x400000`–`0x4AFFFF` | Periféricos (UART, panel, NES, PS2, I2C, I2S, MAX7219…), sin cambios. |
| `0x800000`–`0xBFFFFF` | Flash de arranque; el programa empieza en `0x820000`. |

La CPU direcciona 24 bits y el bit 23 elige la flash, así que el procesador
solo ve la memoria 0 (los primeros 8 MB). Rendimiento: un `lw` tarda hasta 80
ciclos de 27 MHz (~3 µs), un `sw` 63 y un `sb`/`sh` 141 (lectura más escritura).

---

## 2. Contenido de esta carpeta

Los archivos están en las mismas rutas que deben ocupar dentro de KUBIX:

```
integracion/
├── README.md                          ← esta guía
├── rtl/
│   ├── bench_quark_flash_spiram.v     ← banco de prueba del SoC completo
│   └── cores/spiram/
│       ├── spiram_ctrl.v, acceso.v, decodificacion.v, direccionamiento.v,
│       │   escritura.v, espera.v, inicializacion.v, lectura.v,
│       │   pausa_cem.v, reloj.v, serial.v, vigilante_cem.v
│       │                              ← el controlador: copia exacta de ../rtl
│       ├── spiram_mem.v               ← el adaptador de bus
│       ├── spiram_mem_TB.v            ← su banco de prueba
│       ├── README.md                  ← descripción técnica del adaptador
│       └── sim/
│           ├── aps6404l_modelo.v      ← modelo de la memoria (solo simulación)
│           └── sn74hcs138_modelo.v    ← modelo del decodificador (solo simulación)
├── firmware/PROGRAMS/
│   ├── spiram_test.c                  ← prueba de la RAM (simulación y placa)
│   └── spiram_stress.c                ← prueba de esfuerzo (opcional)
└── parche/
    └── integracion_spiram_kubix.patch ← todos los cambios en un solo parche
```

---

## 3. Requisitos

- Un clon de KUBIX: `git clone https://github.com/KUBIX2026/KUBIX.git`.
- Las herramientas de KUBIX para la Tang Nano 9K: yosys, nextpnr-himbaechel,
  gowin_pack y openFPGALoader (OSS CAD Suite), e iverilog para simular.
- La toolchain RISC-V y las librerías de KUBIX: `make -C firmware libs` desde
  la raíz de KUBIX (sección 3.2 de su README; la primera vez descarga la
  toolchain en `firmware/TOOLCHAIN/`).

---

## 4. Opción rápida: aplicar el parche

`parche/integracion_spiram_kubix.patch` hace los pasos 5.1 a 5.6 de una vez.
Se generó sobre KUBIX `main` en el commit `93ecc9c` (13-dic-2026). Desde la raíz
del clon de KUBIX:

```bash
git switch -c integracion-spiram
git apply --check /ruta/a/integracion/parche/integracion_spiram_kubix.patch
git apply /ruta/a/integracion/parche/integracion_spiram_kubix.patch
git status        # 19 archivos nuevos y 7 modificados
```

Si `--check` falla, `main` cambió después de ese commit: sigue el paso a paso
manual de la sección 5, que no depende de la versión.

---

## 5. Paso a paso manual

### 5.1 Copiar los archivos nuevos

Desde la raíz de KUBIX (cambia `/ruta/a/integracion` por la ruta de esta
carpeta):

```bash
cp -r /ruta/a/integracion/rtl/cores/spiram rtl/cores/
cp /ruta/a/integracion/rtl/bench_quark_flash_spiram.v rtl/
cp /ruta/a/integracion/firmware/PROGRAMS/spiram_test.c firmware/PROGRAMS/
cp /ruta/a/integracion/firmware/PROGRAMS/spiram_stress.c firmware/PROGRAMS/   # opcional
```

### 5.2 `rtl/SOC.v`: cuatro cambios

Todo lo nuevo va dentro de `` `ifdef SPIRAM ``: sin esa definición, el SoC
queda exactamente como antes (con la BRAM), así que las demás placas no se ven
afectadas.

**a) Puertos.** Al final de la lista de puertos del módulo `SOC`, justo antes
de `);`, después del último puerto (hoy `output MAX7219_CS`, **sin** coma):

```verilog
`ifdef SPIRAM
    // SPI-RAM (4 x APS6404L + SN74HCS138): RAM del procesador
   ,output       spiram_sclk,
    inout  [3:0] spiram_sio,
    output       spiram_ce_n,
    output [1:0] spiram_sel
`endif
);
```

La coma va al principio de `,output`, porque el puerto anterior no la tiene.

**b) Señal de espera.** Junto a las demás declaraciones de `wire` del inicio
(por ejemplo, después de `wire ps2_interrupt_request;`):

```verilog
  wire ram_busy;                // la RAM pide espera (SPI-RAM); 0 con BRAM
```

**c) Conexión a la CPU.** En la instancia de la CPU (`FemtoRV32 CPU (...)`),
cambiar:

```verilog
      .mem_rbusy(flash_rbusy),
      .mem_wbusy(1'b0),
```
por:
```verilog
      .mem_rbusy(flash_rbusy | ram_busy),
      .mem_wbusy(ram_busy),
```

**d) La RAM.** Envolver la instancia de la BRAM (`bram #(...) RAM (...);`)
así, sin cambiar la BRAM:

```verilog
`ifdef SPIRAM
  spiram_mem RAM (
      .clk   (clk),
      .reset (!cpu_resetn),
      .sel   (cs[0]),            // ventana por defecto: lo que no es flash ni periférico
      .addr  (mem_addr[24:0]),
      .rstrb (mem_rstrb),
      .wmask (mem_wmask),
      .wdata (mem_wdata),
      .rdata (RAM_rdata),
      .busy  (ram_busy),
      .sclk_o(spiram_sclk),
      .sio_io(spiram_sio),
      .ce_n_o(spiram_ce_n),
      .sel_o (spiram_sel)
  );
`else
  assign ram_busy = 1'b0;       // la BRAM responde en un ciclo

  bram #(
      ... (la instancia de la BRAM, sin cambios) ...
  );
`endif
```

La salida `RAM_rdata` y el selector `cs[0]` ya existen en `SOC.v` (los usa la
BRAM); no hay que tocar el decodificador de direcciones ni el multiplexor de
lectura.

### 5.3 `rtl/Makefile`

**a) Fuentes.** Después del último bloque `COMM_OBJS += ...` de los periféricos
y antes de `OBJS += $(COMM_OBJS)`:

```make
# SPI-RAM (4 x APS6404L + SN74HCS138, núcleo de KUBIX2026/SPI_RAM sin cambios):
# es la RAM del procesador cuando SOC.v se compila con -DSPIRAM (Tang Nano 9K,
# ver boards/gowin/tang_nano_9k.mk). Sin -DSPIRAM estos módulos no se usan.
SPIRAM_DIR  = cores/spiram
SPIRAM_OBJS = acceso.v decodificacion.v direccionamiento.v escritura.v espera.v \
              inicializacion.v lectura.v pausa_cem.v reloj.v serial.v \
              spiram_ctrl.v vigilante_cem.v spiram_mem.v
COMM_OBJS += $(addprefix $(SPIRAM_DIR)/,$(SPIRAM_OBJS))
SPIRAM_SIM_MODELS = $(SPIRAM_DIR)/sim/aps6404l_modelo.v $(SPIRAM_DIR)/sim/sn74hcs138_modelo.v
```

**b) Pruebas.** Agregar `sim_spiram_mem sim_quark_flash_spiram` a la línea
`.PHONY:` y estas dos reglas junto a las demás de simulación (las líneas de
comandos empiezan con un **tabulador**):

```make
# SPI-RAM: prueba del envoltorio spiram_mem con los modelos de las memorias.
# Termina con "PASS: spiram_mem ...".
sim_spiram_mem:
	iverilog -g2012 -s spiram_mem_TB -o spiram_mem_TB.out $(SPIRAM_DIR)/spiram_mem_TB.v $(addprefix $(SPIRAM_DIR)/,$(SPIRAM_OBJS)) $(SPIRAM_SIM_MODELS)
	vvp spiram_mem_TB.out

# SPI-RAM: SOC con -DSPIRAM arrancando desde la flash con spiram_test.c (pila y
# datos en la SPI-RAM). Termina con "PASS: SOC + flash de arranque + SPI-RAM".
sim_quark_flash_spiram:
	$(MAKE) -C ../firmware/PROGRAMS -f Makefile.boot PROG=spiram_test hex
	cp ../firmware/PROGRAMS/flash.hex flash.hex
	iverilog -g2012 -DBENCH -DSPIRAM -s bench_quark_flash_spiram -o bench_quark_flash_spiram.out bench_quark_flash_spiram.v $(SIM_DUT_OBJS) $(SPIRAM_SIM_MODELS)
	vvp bench_quark_flash_spiram.out
```

### 5.4 `rtl/boards/gowin/tang_nano_9k.mk`: activar la SPI-RAM

**a)** Junto a las demás variables `NANO9K_...`:

```make
# -DSPIRAM: la RAM del procesador es la SPI-RAM (cores/spiram, pines en
# kubix_tang_nano_9k.cst). Con NANO9K_DEFINES= se vuelve a la BRAM de 8 KB
# (y hay que quitar los pines spiram_* del .cst).
NANO9K_DEFINES  ?= -DSPIRAM
```

**b)** En la regla `NANO9K.synth`, pasar la definición a yosys:

```make
	"$(NANO9K_YOSYS)" ... -p 'read_verilog $(NANO9K_DEFINES) $(OBJS); synth_gowin ...'
```

(solo se agrega `$(NANO9K_DEFINES)` después de `read_verilog`; el resto de la
línea queda como esté).

### 5.5 Pines: `rtl/boards/gowin/kubix_tang_nano_9k.cst`

La SPI-RAM usa **8 señales**. La alimentación y las tierras del módulo no son
pines del FPGA (ver más abajo).

**Reglas para elegir los pines:**

- Solo pines de 3,3 V: en la Tang Nano 9K, los pines 79-86 son del banco de 1,8 V.
- Mejor fuera del HDMI: los pines 70-75 tienen pull-up en la placa.
- Las 4 SIO juntas y cerca de un GND; SCLK separada de las SIO.
- Los pines 48, 49, 76 y 77 también van al conector de la pantalla SPI de
  1,14": ese conector debe quedar vacío.
- Ningún pin repetido con otro periférico: revisar el `.cst` vigente.

**Asignaciones:**

| Señal | Recomendada | Provisional (la del parche) |
|---|---|---|
| `spiram_sio[0]` … `spiram_sio[3]` | 48, 49, 31, 32 (J6-19 a J6-22, junto a GND J6-23) | 74, 73, 31, 32 |
| `spiram_sclk` | 55 | 55 |
| `spiram_ce_n` (/SS del decodificador) | 38 | 38 |
| `spiram_sel[0]`, `spiram_sel[1]` (CS0, CS1) | 37, 39 | 37, 39 |

- **La recomendada** no usa pines del HDMI y deja las SIO como en la prueba en
  placa. Requiere mover el I2C, que hoy está en 48/49; los pines 71/72 le
  sirven porque tienen el pull-up que el I2C necesita.
- **La provisional** es la que trae el parche, sin chocar con nada del `main`
  del 13-dic-2026. El 55 queda entre las líneas RGB1 del panel (54 y 56):
  conviene llevar ese cable separado.

Bloque para el `.cst` (provisional; cambiar los números si se usa otra
asignación):

```
// ---- SPI-RAM (4 x APS6404L + SN74HCS138): RAM del procesador (-DSPIRAM) ----
IO_LOC "spiram_sio[0]" 74;
IO_PORT "spiram_sio[0]" IO_TYPE=LVCMOS33 PULL_MODE=UP DRIVE=4;
IO_LOC "spiram_sio[1]" 73;
IO_PORT "spiram_sio[1]" IO_TYPE=LVCMOS33 PULL_MODE=UP DRIVE=4;
IO_LOC "spiram_sio[2]" 31;
IO_PORT "spiram_sio[2]" IO_TYPE=LVCMOS33 PULL_MODE=UP DRIVE=4;
IO_LOC "spiram_sio[3]" 32;
IO_PORT "spiram_sio[3]" IO_TYPE=LVCMOS33 PULL_MODE=UP DRIVE=4;
IO_LOC "spiram_sclk" 55;
IO_PORT "spiram_sclk" IO_TYPE=LVCMOS33 DRIVE=4;
IO_LOC "spiram_ce_n" 38;
IO_PORT "spiram_ce_n" IO_TYPE=LVCMOS33 PULL_MODE=UP DRIVE=4;
IO_LOC "spiram_sel[0]" 37;
IO_PORT "spiram_sel[0]" IO_TYPE=LVCMOS33 DRIVE=4;
IO_LOC "spiram_sel[1]" 39;
IO_PORT "spiram_sel[1]" IO_TYPE=LVCMOS33 DRIVE=4;
```

`DRIVE=4` da flancos suaves; los `PULL_MODE=UP` dejan las líneas en reposo
mientras el controlador no las maneja.

**Alimentación y tierra.** El módulo es de 3,3 V (APS6404L-3SQR). Puede
alimentarse desde otra fuente para no cargar la placa, pero **siempre con la
tierra común con la Tang Nano 9K**.

**Cableado** (lecciones de la prueba en placa): jumpers cortos; los grupos de
datos, de control y SCLK por separado, sin cinta común; un retorno de tierra
junto a las SIO.

### 5.6 Firmware y enlazador

**El código de los programas no cambia.** El `.ld` de los juegos
(`firmware/CRT/spiflash_testbench.ld`) ya pone la RAM en `0x00000000` con
128 KB y la pila en `0x20000`: con la SPI-RAM esas direcciones son memoria
real (con la BRAM de 8 KB se repetían cada 8 KB).

**Un solo cambio en ese `.ld`**, necesario para enlazar los juegos con el gcc
de KUBIX (no es propio de la SPI-RAM, pero sin él `make NANO9K.fw` falla con
`cannot find wait_cycles.o`). Cambiar la línea:

```
	wait_cycles.o(.text)
```
por:
```
	*/libfemtorv32.a:wait_cycles.o(.text)
```

Escrita solo como `wait_cycles.o`, GNU ld la busca como archivo suelto en la
carpeta del programa. Con la ruta de la librería toma el objeto de
`libfemtorv32.a`, igual que la línea de `ssd1351_1331.o` que está justo arriba.

---

## 6. Comprobar en simulación

Desde `rtl/`:

```bash
make sim_spiram_mem
```
Debe terminar con `PASS: spiram_mem (lw/sw/sh/sb, peticiones en la inicializacion, 4 memorias)`.

```bash
make sim_quark_flash_spiram
```
Compila `spiram_test.c`, arranca el SoC desde el modelo de flash y debe
terminar con `PASS: SOC + flash de arranque + SPI-RAM como RAM (spiram_test.c)`.
Simula unos 60 ms, así que puede tardar varios minutos.

---

## 7. Sintetizar y cargar en la Tang Nano 9K

Desde `rtl/` (si las herramientas no están en las rutas por defecto del
`tang_nano_9k.mk`, pasarlas como variables):

```bash
make NANO9K.synth NANO9K_YOSYS=yosys NANO9K_NEXTPNR=nextpnr-himbaechel NANO9K_PACK=gowin_pack 2>&1 | tee synth.txt
grep -i "max frequency" synth.txt
```

Debe crear `SOC.fs` y la línea del reloj debe decir `PASS at 27.00 MHz`. Luego:

```bash
make NANO9K.prog
```

---

## 8. Probar en la placa

**a) Compilar la prueba** (desde `firmware/PROGRAMS/`):

```bash
make -f Makefile.boot PROG=spiram_test
```

**b) Grabarla** en la flash de arranque, en el desplazamiento `0x20000`, con el
procedimiento de KUBIX (`firmware/PROGRAMS/README_boot.md`). Si después de
grabar el FPGA perdió el diseño, volver a correr `make NANO9K.prog`.

**c) Abrir la consola serie** (57600 8N1). Con el puente USB de la Tang Nano 9K
hay que forzar la velocidad antes de abrirla, y otra vez cada vez que corre
openFPGALoader (si no, se ve basura o nada):

```bash
sudo sh -c 'stty -F /dev/ttyUSB1 9600; stty -F /dev/ttyUSB1 57600 raw -echo; timeout 1 cat /dev/ttyUSB1 > /dev/null'
sudo picocom -b 57600 /dev/ttyUSB1
```

**d) Presionar el botón de reset.** Debe salir:

```
SPI-RAM como RAM de KUBIX
palabras (256): OK
sb/sh/lb/lh: OK
0x000000 y 0x3FFFFC: OK
pila (300 niveles): OK
SPIRAM-RAM: PASS
SPIRAM-RAM: PASS
...
```

La última línea se repite cada ~2 s. Si alguna prueba dice `MAL`, la línea
final dice `SPIRAM-RAM: FAIL`.

**e) Opcional: prueba de esfuerzo.** `spiram_stress.c` escribe y lee unos
123 KB por ronda (palabras y bytes) y escribe una línea por ronda con los
errores y la primera dirección que falló:

```bash
make -f Makefile.boot PROG=spiram_stress
```
(se graba y se observa igual que `spiram_test`; debe repetir `STRESS: PASS`).

**f) Los juegos.** Desde `rtl/`: `make NANO9K.fw`, grabar
`firmware/PROGRAMS/main.spiflash.bin` en `0x20000` y `make NANO9K.prog`. El
bitstream es el mismo; no hay que volver a sintetizar.

---

## 9. Problemas conocidos

| Síntoma | Causa | Solución |
|---|---|---|
| `cannot find wait_cycles.o` al compilar los juegos | Línea del `.ld` sin la ruta de la librería | Paso 5.6 |
| picocom muestra basura o nada | El puente USB de la placa no toma la velocidad pedida | Comando `stty` del paso 8c, antes de cada apertura |
| Nada por la consola después de grabar la flash con openFPGALoader | Grabar con `--external-flash` deja el FPGA sin el diseño | `make NANO9K.prog` después de grabar |
| Un programa se cuelga justo al escribir en la dirección `0x000000` | Con `-O2`, gcc trata `*(T *)0` como puntero nulo y pone un trap (`ebreak`), que la FemtoRV32 ejecuta como `MRET` | No escribir en la dirección 0 con un puntero constante; ver `dir_fija()` en `spiram_test.c` |
| `make` no recompila tras cambiar solo opciones del compilador | `make` no sigue las opciones | Borrar el `.o` (por ejemplo `rm main.o`) antes de compilar |
| La síntesis pone pines al azar | Algún puerto del SoC no tiene `IO_LOC` en el `.cst` | Asignar todos los puertos, incluidos los 8 `spiram_*` |

**El botón de reset funciona:** reinicia el SoC y el controlador vuelve a
inicializar las memorias, que siguen encendidas. Si la RAM dejara de responder,
apagar y encender el módulo.

---

## 10. Estado de la verificación

| Qué | Dónde | Resultado |
|---|---|---|
| Controlador solo, 4 memorias, como periférico (SoC del repo del curso) | Tang Nano 9K | 47 rondas, 3243 accesos OK, 0 errores |
| `spiram_mem_TB`: `lw`/`sw`/`sb`/`sh`, peticiones durante la inicialización, 4 memorias, 400 operaciones al azar | Simulación | PASS (y detecta un adaptador sin mezcla o sin espera) |
| SoC de KUBIX + `spiram_test.c` | Simulación, KUBIX `main` `93ecc9c` | PASS |
| SoC de KUBIX (FemtoRV32 `quark_un_irq`, `-DSPIRAM`) + `spiram_test.c`: palabras, `sb`/`sh`/`lb`/`lh`, extremos de la ventana, pila de 300 niveles | Tang Nano 9K, 12-dic-2026 | PASS; el botón de reset funciona |
| Juegos de KUBIX (`main.c`) con la SPI-RAM | Simulación, KUBIX del 12-dic | Mismas 12288 escrituras al panel e imagen final idéntica que con la BRAM |
| Juegos de KUBIX en la placa | Tang Nano 9K | Pendiente |

La prueba en placa del 12-dic usó la flash de la Tang Nano 9K para arrancar y
las SIO en 48, 49, 31 y 32, SCLK en 77 y /SS, CS0, CS1 en 38, 37 y 39.

---

## 11. Referencias

- Controlador y su documentación: [`../cores/spiram/rtl`](../cores/spiram/rtl) y [`../README.md`](../README.md)
  de este repositorio.
- Adaptador: [`rtl/cores/spiram/README.md`](rtl/cores/spiram/README.md).
- Consola: [KUBIX2026/KUBIX](https://github.com/KUBIX2026/KUBIX), en especial
  su `README.md` y `firmware/PROGRAMS/README_boot.md`.
- Memoria: hoja de datos de la APS6404L-3SQR (AP Memory).
