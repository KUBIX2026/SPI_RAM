# Firmware de la SPI-RAM

Driver y aplicación de prueba de `perip_spiram` para la FemtoRV32 del curso. Se compilan dentro de `digital_UN`, en `basic_circuits/test_peripherals/firmware/c/`; aquí están las copias de los archivos propios del periférico.

| Archivo aquí | Ruta en `digital_UN` | Contenido |
|---|---|---|
| `hwspiram.c` | `firmware/c/libfemtorv/hwspiram.c` | Driver: acceso a registros, espera de `BUSY` y lectura/escritura de una palabra. |
| `test_spiram.c` | `firmware/c/test_spiram.c` | Prueba: escribe y lee las 4 memorias, informa por UART y con el LED. |
| (fragmento abajo) | `firmware/c/libfemtorv/include/peripheral_registers.h` | `SPIRAM_BASE`, offsets, bits y `SPIRAM_WAIT_POLLS`. |
| (fragmento abajo) | `firmware/c/libfemtorv/include/femtorv32.h` | Prototipos `hw_spiram_*`. |

La UART es solo el canal hacia el PC: la memoria se maneja por los registros CSR del periférico, que genera las tramas QPI.

## Compilar y simular (desde `digital_UN/basic_circuits/test_peripherals/rtl`)

```bash
make sim_spiram
```

Compila `test_spiram.c` con el objetivo `spiram_firmware`, copia la imagen a `rtl/firmware.hex`, la compara con la copia de la carpeta de simulación y simula el SoC con las cuatro PSRAM modeladas. Termina con `PASS: SoC + perip_spiram + test_spiram.c (UART y LED)`.

`hwspiram.o` también está en `OBJECTS` de `libfemtorv/Makefile`, así que queda en `libfemtorv.a`. La prueba lo enlaza directamente, como `ps2_firmware` enlaza `hwps2.o`.

## Registros (peripheral_registers.h)

```c
/* SPI-RAM (rtl/cores/spiram/perip_spiram.v, cs[4]): cuatro PSRAM APS6404L de
 * 8 MB en modo QPI, 32 MB en total. Offsets en BYTES; usar spiram[OFFSET/4].
 * Solo accesos de 32 bits (lw/sw): el periferico no usa la mascara de bytes.
 * El bus del SoC no tiene espera (mem_rbusy = mem_wbusy = 0): un lw o sw no
 * puede durar lo que tarda la memoria. Cada palabra se pide con CTRL y se
 * espera leyendo STATUS hasta BUSY = 0 (sondeo; no hay interrupcion).
 *   Escribir: ADDR = dir; WDATA = dato; CTRL = WRITE; esperar BUSY = 0.
 *   Leer:     ADDR = dir; CTRL = READ; esperar BUSY = 0; dato = RDATA.
 * Tras el reset, BUSY = 1 durante la inicializacion de las memorias (~163 us).
 * Solo se decodifican addr[4:0]: la tabla se repite cada 32 bytes dentro de
 * 0x00410000 - 0x0041FFFF; 0x14 - 0x1C se leen como 0.
 */
#define SPIRAM_BASE 0x00410000u
#define SPIRAM_ADDR 0x00u   /* R/W [24:0]: direccion de byte; [1:0] se ignoran. */
#define SPIRAM_WDATA 0x04u  /* R/W: palabra que se escribira. */
#define SPIRAM_CTRL 0x08u   /* W: orden (se ignora si BUSY = 1). R: orden pendiente. */
#define SPIRAM_RDATA 0x0cu  /* R: ultima palabra leida. Las escrituras se ignoran. */
#define SPIRAM_STATUS 0x10u /* R: BUSY, WBUSY, RBUSY. Las escrituras se ignoran. */
#define SPIRAM_CTRL_READ (1u << 0)  /* Pedir una lectura de la palabra en ADDR. */
#define SPIRAM_CTRL_WRITE (1u << 1) /* Pedir una escritura; con los dos bits, escribe. */
#define SPIRAM_STATUS_BUSY (1u << 0)  /* Orden pendiente, en curso o inicializacion. */
#define SPIRAM_STATUS_WBUSY (1u << 1) /* Escritura en curso (o inicializacion). */
#define SPIRAM_STATUS_RBUSY (1u << 2) /* Lectura en curso (o inicializacion). */
#define SPIRAM_ADDR_MASK 0x01fffffcu  /* Palabras alineadas de los 32 MB. */
#define SPIRAM_BYTES 0x02000000u      /* 32 MB. */
#define SPIRAM_CHIP_BYTES 0x00800000u /* 8 MB por memoria; addr[24:23] la elige. */
#define SPIRAM_WAIT_POLLS 100000u     /* Lecturas de STATUS antes de rendirse. */
```

## API (femtorv32.h)

```c
/* SPI-RAM: offsets en bytes y bits en peripheral_registers.h.
 * read/write: un acceso MMIO de 32 bits a un registro del periferico.
 * wait: lee STATUS hasta BUSY = 0; 0 = libre, -1 = sigue ocupado tras
 * max_polls lecturas. *_word: una palabra de la PSRAM por sondeo; devuelven
 * 0, o -1 si BUSY no baja (la operacion puede no haberse hecho). */
extern uint32_t hw_spiram_read(uint32_t offset);
extern void hw_spiram_write(uint32_t offset, uint32_t value);
extern int hw_spiram_wait(uint32_t max_polls);
extern int hw_spiram_write_word(uint32_t addr, uint32_t data);
extern int hw_spiram_read_word(uint32_t addr, uint32_t *data);
```
