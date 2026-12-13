# `rtl/` — periférico SPI-RAM (`perip_spiram` / `spiram_ctrl`)

Código Verilog, testbenches, configuraciones de GTKWave y `Makefile` del controlador Quad-SPI para las cuatro PSRAM APS6404L-3SQR de la consola. Es el contenido que la plantilla de entregas llama `codigo_verilog_testbench_waveform/`.

## Módulos y trazabilidad

Cada módulo corresponde a una página del diagrama de bloques, a un diagrama de estados y a un diagrama funcional. Los nombres de estados y señales del código son los mismos de los diagramas.

| Archivo | Bloques | Estados | Funcional | Contenido |
|---|---|---|---|---|
| `perip_spiram.v` | — (envoltorio CSR) | — | — | **Módulo superior del proyecto.** Registros CSR y conexión al bus del SoC |
| `spiram_ctrl.v` | `B0` | `E0_GENERAL` | `0_PROCESOS` | Controlador completo: instancias, registros compartidos `ce_n_o`, `sel_o`, `qpi` y compuertas OR de las llamadas |
| `reloj.v` | `B1` | `E1_RELOJ` | `1_RELOJ` | P2: pulsos `sclk_tick` |
| `espera.v` | `B2` | `E2_ESPERA` | `2_ESPERA` | Esperas `T_PWR`, `T_DEC`, `T_GAP`, `T_CPH` |
| `vigilante_cem.v` | `B3` | `E3_VIGILANTE_CEM` | `3_VIGILANTE_CEM` | P3: aviso `t_cem` |
| `serial.v` | `B4` | `E4_SERIAL` | `4_SERIAL` | Desplazamiento SPI/QPI, SCLK y buffers tri-estado |
| `pausa_cem.v` | `B5` | `E5_PAUSA_CEM` | `11_PAUSA_CEM` | Pausa por tCEM (con `ACTIVAR_CHIP` y `LIBERAR_CHIP` en línea) |
| `inicializacion.v` | `B6` | `E6_INICIALIZACION` | `5_INICIALIZACION` | 0x66, 0x99, 0x35 a las 4 memorias |
| `acceso.v` | `B7` | `E7_ACCESO` | `6_ACCESO` | Atención de peticiones, `rdata`, `wbusy` / `rbusy` |
| `decodificacion.v` | `B8` | — | `7_DECODIFICACION` | `sel = addr_r[24:23]` |
| `direccionamiento.v` | `B9` | `E8_DIRECCIONAMIENTO` | `8_DIRECCIONAMIENTO` | Envío de la dirección |
| `escritura.v` | `B10` | `E9_ESCRITURA` | `9_ESCRITURA` | Envío de la palabra (`palabra_tx`) |
| `lectura.v` | `B11` | `E10_LECTURA` | `10_LECTURA` | Espera y recepción (`palabra = swap(sr)`) |

Archivos de apoyo (solo simulación, no sintetizables): `aps6404l_modelo.v` (modelo de la PSRAM), `sn74hcs138_modelo.v` (modelo del decodificador) y `tbuf_modelo.v` (modelo de la celda tri-estado `$_TBUF_` de Yosys, que solo usa `make sim_post_syn`).

Cada módulo tiene su `nombre_TB.v` (testbench automático, imprime `PASS` o `FAIL`) y su `nombre_sim.gtkw` (señales agrupadas para GTKWave).

## Interfaz con el SoC (bus CSR)

El bus CSR de la consola no tiene señales de ocupado (`mem_rbusy` y `mem_wbusy` están fijos en 0 en `SOC.v`), así que la CPU no puede quedarse esperando dentro de un `lw` o un `sw`. Por eso `perip_spiram` envuelve a `spiram_ctrl` con registros, igual que `perip_test` envuelve a `mult_32` en la plantilla. El firmware escribe la dirección y el dato, da la orden y consulta `STATUS` hasta que `BUSY` baje.

**Región asignada:** `0x00410000 – 0x0041FFFF` (SPI-RAM en el mapa de memoria del curso, `2026_1/README.md`). En `basic_circuits/test_peripherals/rtl/SOC.v` de `digital_UN` la selecciona `cs[4]`. El periférico usa `addr[4:0]` y el `rst` es activo en alto: el SoC conecta `!resetn`, como en los demás periféricos.

| Desplazamiento | Registro | Acceso | Descripción |
|---|---|---|---|
| `0x00` | `ADDR` | R/W | `[24:0]` dirección de byte dentro de los 32 MB. Los bits `[1:0]` se ignoran (palabras alineadas). `[24:23]` eligen la memoria. |
| `0x04` | `WDATA` | R/W | Palabra que se va a escribir. |
| `0x08` | `CTRL` | R/W | Escribir `1` en el bit 0 = leer, `1` en el bit 1 = escribir. Se ignora si `BUSY = 1`. Al leerlo, devuelve la orden pendiente. |
| `0x0C` | `RDATA` | R | Última palabra leída. |
| `0x10` | `STATUS` | R | Bit 0 `BUSY` (orden pendiente o en curso, incluida la inicialización), bit 1 `WBUSY`, bit 2 `RBUSY`. |

Uso desde C, con el driver `hwspiram.c` (en `firmware/` de este repositorio y en `libfemtorv/` de `digital_UN`):

```c
#include <femtorv32.h>                      /* prototipos hw_spiram_* */
#include "include/peripheral_registers.h"   /* SPIRAM_BASE, offsets y bits */

uint32_t leido;
hw_spiram_write_word(0x00800000u, 0xA525A5A5u);   /* memoria 1, primera palabra */
hw_spiram_read_word(0x00800000u, &leido);         /* espera BUSY = 0 y lee RDATA */
```

Las dos funciones esperan `STATUS.BUSY = 0` por sondeo y devuelven `-1` si no baja tras `SPIRAM_WAIT_POLLS` lecturas.

Siempre se transfieren palabras completas de 32 bits. Por eso ya no hace falta el adaptador de escrituras parciales (`mem_wmask`). Si el firmware necesita escribir un byte, lo hace leyendo, modificando y escribiendo la palabra.

## Pines

| Señal | Destino |
|---|---|
| `sclk_o` | SCLK de las 4 memorias (pin 6) |
| `sio_io[3:0]` | SIO3..SIO0 de las 4 memorias (pines 7, 3, 2, 5), bidireccionales |
| `ce_n_o` | G0# del SN74HCS138 (pin 4) |
| `sel_o[1:0]` | A1 (pin 2) y A0 (pin 1) del SN74HCS138; Y0..Y3 van a CE# de las memorias 0..3 |

## Parámetros (reloj de 27 MHz)

| Parámetro | Valor | Significado |
|---|---|---|
| `DIV_H` | 1 | Ciclos de clk por medio periodo de SCLK. SCLK = 13,5 MHz. |
| `T_PWR` | 4050 | 150 µs de encendido. |
| `T_DEC`, `T_GAP`, `T_CPH` | 2 | Propagación del 138, CE# en alto entre comandos y entre transacciones. |
| `T_CEM_LIM` | 88 | Aviso de VIGILANTE_CEM (3,3 µs con CE# en bajo). |
| `N_DUMMY` | 6 | Ciclos de espera de la lectura `0xEB`. |

## Cómo usar el `Makefile`

Requisitos: `iverilog`, `gtkwave`, `yosys` y `netlist2svg` (el de las herramientas del curso; si no está, el `Makefile` usa `netlistsvg`). `TARGET` es por defecto el módulo superior (`perip_spiram`).

```bash
make test                         # corre los 13 testbenches y resume PASS / FAIL
make sim                          # simulación RTL de perip_spiram y GTKWave
make sim TARGET=serial            # lo mismo para otro módulo
make sim_post_syn                 # síntesis con Yosys y simulación de la netlist
make sim_post_syn TARGET=acceso
make svg                          # diagrama RTL de perip_spiram
make svg_todos                    # los .svg de los 13 módulos (sin abrir el navegador)
make clean                        # borra resultados (no borra los .svg)
```

`sim_post_syn` usa la carpeta `lattice_sim/`, que es la del curso (`femtoRV/basic/rtl/cores/ws2812/lattice_sim`) copiada sin cambios. No se usa la biblioteca instalada con Yosys: en esa versión, `cells_ff.vh` y `cells_io.vh` se incluyen dos veces (desde `common_sim.vh` y al final de `cells_sim_ecp5.v`) y no tienen guardas `` `ifndef ``, así que Icarus declara dos veces cada módulo. La copia del curso sí tiene las guardas.

`synth_ecp5` no inserta buffers de entrada/salida, así que los cuatro tri-estado de `sio_io` quedan en la netlist como celdas `$_TBUF_`. Su modelo está en `tbuf_modelo.v`, que `sim_post_syn` agrega a la compilación. La advertencia de Yosys «limited support for tri-state logic» es esperada por esos pines.

En los testbenches, lo que depende de parámetros o de señales internas del diseño (la copia de RELOJ con `DIV_H = 3`, la segunda copia del controlador con `T_CEM_LIM = 12` y el conteo de pausas) está dentro de `` `ifdef BENCH ``. `make sim` define `BENCH`; `make sim_post_syn` no, porque la netlist sintetizada no tiene parámetros ni jerarquía interna.

## Qué verifica cada testbench

| Testbench | Comprueba |
|---|---|
| `reloj_TB` | Un pulso cada `DIV_H` ciclos solo con `en = 1` (`DIV_H` = 1 y 3). |
| `espera_TB` | `T_DONE` a los `T + 1` ciclos para PWR, DEC, GAP y CPH, y de un ciclo. |
| `vigilante_cem_TB` | `t_cem` a los `T_CEM_LIM + 2` ciclos; se mantiene y se reinicia con CE# en alto. |
| `serial_TB` | TX en SPI y en QPI con cada `d_sel`, DUMMY, RX en `sr`, número de ciclos, SCLK en 0 al final, bus liberado, medio periodo. |
| `pausa_cem_TB` | Los tres caminos de E5: sin pausa (2 ciclos), pausa en escritura y pausa en lectura. |
| `inicializacion_TB` | La secuencia completa de E6 en las 4 memorias, `qpi`, `init_done` y `busy_i`. |
| `acceso_TB` | Ocupado durante la inicialización y en `A_INIT`, captura, secuencia de E7 en escritura y lectura, `rdata`, `wbusy` / `rbusy`. |
| `decodificacion_TB` | `sel = addr_r[24:23]` en los bordes de las memorias y con direcciones aleatorias. |
| `direccionamiento_TB` | `SERIAL(TX, {A, 8'b0}, 6)` con `A = {0, addr_r[22:2], 00}`. |
| `escritura_TB` | PAUSA_CEM antes de SERIAL y bytes invertidos en `palabra_tx`. |
| `lectura_TB` | DUMMY, PAUSA_CEM y RX en orden, y `palabra = swap(sr)`. |
| `spiram_ctrl_TB` | Controlador con el 138 y las 4 memorias: inicialización, escritura y lectura al inicio, en la mitad y al final de cada memoria, orden de bytes, que cada palabra llegue solo a su memoria, tiempos (encendido, tCPH, tRST, modo 0, CE# < 4 µs). Una segunda copia con `T_CEM_LIM = 12` ejecuta PAUSA_CEM en las 27 transacciones. |
| `perip_spiram_TB` | Igual que lo haría el firmware por CSR, con la temporización de la FemtoRV32: valores tras el reset, `cs = 0` sin efecto, offsets `0x14`–`0x1C` en 0, `RDATA` y `STATUS` de solo lectura, `BUSY` en la inicialización, orden ignorada mientras está ocupado (sin alterar la transacción en curso), `CTRL = 3` escribe y `CTRL = 0` no da orden, lectura de `ADDR`/`WDATA`, escritura y lectura en las 4 memorias. |

Los modelos de la memoria y del 138 cuentan sus propias violaciones de protocolo y de tiempos, y los testbenches del diseño completo las suman a sus errores.

**Resultados:** los 13 testbenches dan `PASS`. La inicialización termina a los 163 µs, y CE# está en bajo como máximo 2,6 µs por transacción. La simulación RTL se hizo con OSS CVC y se repitió con Icarus Verilog (`make test`), con el mismo resultado. Los `.svg` y `make sim_post_syn` necesitan Yosys, así que se generan localmente.

## Correcciones de diseño encontradas al implementar

Estas dos diferencias salieron de las simulaciones; ya están en los diagramas de estados (`E7`) y de bloques (`B4`, `B7`, `B0`):

1. **SERIAL guarda también `d_sel`** (registro `d_sel_r`, cargado con `ciclos_ld` en `S_IDLE`). Quien llama solo mantiene `d_sel` durante su estado de llamada, pero `sr_ld` ocurre en `S_LD_TX`, un ciclo después. Sin este registro, `sr` se cargaba con `CERO` y no se transmitía ningún comando: el testbench completo daba 173 errores.
2. **`wbusy` / `rbusy` incluyen el término `a_init`** (ACCESO en `A_INIT`). INICIALIZACIÓN baja `busy_i` en `I_END`, pero ACCESO llega a `A_IDLE` dos ciclos después. Una petición hecha en ese intervalo se perdía. Ahora:
   - `wbusy = busy_i OR a_init OR (busy_a AND we_r) OR (a_idle AND req AND wr)`
   - `rbusy = busy_i OR a_init OR (busy_a AND NOT we_r) OR (a_idle AND req AND rd)`
