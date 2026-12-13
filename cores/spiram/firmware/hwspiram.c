/*
 * hwspiram.c - Driver de la SPI-RAM (rtl/cores/spiram/perip_spiram.v)
 *
 * Cuatro PSRAM APS6404L de 8 MB (32 MB) detras de los registros CSR
 * ADDR, WDATA, CTRL, RDATA y STATUS en SPIRAM_BASE (0x00410000, cs[4]).
 *
 * Los offsets estan en BYTES y el puntero es de palabras de 32 bits:
 * spiram[SPIRAM_STATUS / 4] es la palabra en SPIRAM_BASE + 0x10.
 *
 * volatile obliga a hacer cada lw/sw en el bus; no genera esperas. La
 * espera la implementa hw_spiram_wait() leyendo STATUS.BUSY, porque el bus
 * del SoC no detiene a la CPU mientras la memoria trabaja.
 */

#include <femtorv32.h>
#include "include/peripheral_registers.h"

/* Lee el registro en SPIRAM_BASE + offset (offset en bytes, alineado). */
uint32_t hw_spiram_read(uint32_t offset)
{
    volatile uint32_t *spiram = (volatile uint32_t *)SPIRAM_BASE;

    return spiram[offset / 4];
}

/* Escribe el registro en SPIRAM_BASE + offset. El efecto lo define el
 * hardware: RDATA y STATUS ignoran la escritura, y CTRL la ignora si
 * BUSY = 1. */
void hw_spiram_write(uint32_t offset, uint32_t value)
{
    volatile uint32_t *spiram = (volatile uint32_t *)SPIRAM_BASE;

    spiram[offset / 4] = value;
}

/* Espera BUSY = 0 (orden aceptada y terminada, o fin de la inicializacion).
 * Devuelve 0 si quedo libre, o -1 si sigue ocupado tras max_polls lecturas. */
int hw_spiram_wait(uint32_t max_polls)
{
    volatile uint32_t *spiram = (volatile uint32_t *)SPIRAM_BASE;

    while (spiram[SPIRAM_STATUS / 4] & SPIRAM_STATUS_BUSY) {
        if (max_polls == 0u)
            return -1;
        max_polls--;
    }
    return 0;
}

/* Escribe una palabra en la PSRAM y espera a que termine la transaccion. */
int hw_spiram_write_word(uint32_t addr, uint32_t data)
{
    volatile uint32_t *spiram = (volatile uint32_t *)SPIRAM_BASE;

    if (hw_spiram_wait(SPIRAM_WAIT_POLLS) != 0)
        return -1;                      /* CTRL se ignoraria con BUSY = 1 */
    spiram[SPIRAM_ADDR / 4] = addr & SPIRAM_ADDR_MASK;
    spiram[SPIRAM_WDATA / 4] = data;
    spiram[SPIRAM_CTRL / 4] = SPIRAM_CTRL_WRITE;
    return hw_spiram_wait(SPIRAM_WAIT_POLLS);
}

/* Lee una palabra de la PSRAM: pide la lectura, espera y toma RDATA. */
int hw_spiram_read_word(uint32_t addr, uint32_t *data)
{
    volatile uint32_t *spiram = (volatile uint32_t *)SPIRAM_BASE;

    if (hw_spiram_wait(SPIRAM_WAIT_POLLS) != 0)
        return -1;
    spiram[SPIRAM_ADDR / 4] = addr & SPIRAM_ADDR_MASK;
    spiram[SPIRAM_CTRL / 4] = SPIRAM_CTRL_READ;
    if (hw_spiram_wait(SPIRAM_WAIT_POLLS) != 0)
        return -1;
    *data = spiram[SPIRAM_RDATA / 4];
    return 0;
}
