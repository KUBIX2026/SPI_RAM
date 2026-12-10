/*
 * test_spiram.c - Prueba minima de la SPI-RAM (perip_spiram, 0x00410000)
 *
 * Escribe y lee palabras en las cuatro PSRAM, incluidas la primera y la
 * ultima palabra de cada memoria. Hace dos pasadas: un patron y despues su
 * complemento, para que cada bit de dato pase por 0 y por 1. En cada pasada
 * escribe todas las direcciones antes de leer: si dos direcciones fueran a
 * parar a la misma posicion fisica (por ejemplo, otra memoria), la lectura
 * lo detecta.
 *
 * Resultado observable:
 *  - UART (57600 baudios, 8N1): una linea PASS/FAIL por memoria y al final
 *    "SPIRAM: PASS" o "SPIRAM: FAIL".
 *  - LED del SoC (registro ledout de la UART): encendido fijo si todo paso,
 *    parpadeando si algo fallo. Solo se ve si el top de la placa conecta la
 *    salida LEDS del SoC.
 *
 * La UART es el canal hacia el PC; la SPI-RAM se maneja por sus registros
 * CSR y el periferico genera las tramas QPI hacia las memorias.
 */
#include <femtostdlib.h>
#include "libfemtorv/include/peripheral_registers.h"

#define N_MEM 4u
#define N_DIR 5u
#define PARPADEO 400000u

/* Desplazamientos dentro de cada memoria de 8 MB (palabras alineadas). */
static const uint32_t desplaz[N_DIR] = {
    0x000000u, /* primera palabra */
    0x000004u, /* palabra contigua */
    0x2aaaa8u, /* bits de direccion alternados */
    0x555554u,
    0x7ffffcu  /* ultima palabra */
};

/* Primer error de cada memoria. En .bss: ps2_start.S lo pone en cero. */
static uint32_t errores[N_MEM];
static uint32_t f_dir[N_MEM];
static uint32_t f_leido[N_MEM];
static uint32_t f_esperado[N_MEM];

static uint32_t patron(uint32_t addr, uint32_t pasada)
{
    uint32_t p = addr ^ 0xa5a5a5a5u;

    return pasada ? ~p : p;
}

static void esperar(uint32_t vueltas)
{
    for (volatile uint32_t i = 0u; i < vueltas; i++)
        ;
}

int main(void)
{
    int timeout = 0;
    int todo_bien;

    print_string("\r\nSPI-RAM: prueba de escritura y lectura (4 x APS6404L)\r\n");

    /* Tras el reset, BUSY = 1 mientras se inicializan las memorias. */
    if (hw_spiram_wait(SPIRAM_WAIT_POLLS) != 0)
        timeout = 1;

    for (uint32_t pasada = 0u; pasada < 2u && !timeout; pasada++) {
        for (uint32_t c = 0u; c < N_MEM; c++)
            for (uint32_t k = 0u; k < N_DIR; k++) {
                uint32_t dir = c * SPIRAM_CHIP_BYTES + desplaz[k];

                if (hw_spiram_write_word(dir, patron(dir, pasada)) != 0)
                    timeout = 1;
            }
        for (uint32_t c = 0u; c < N_MEM; c++)
            for (uint32_t k = 0u; k < N_DIR; k++) {
                uint32_t dir = c * SPIRAM_CHIP_BYTES + desplaz[k];
                uint32_t esperado = patron(dir, pasada);
                uint32_t leido = 0u;

                if (hw_spiram_read_word(dir, &leido) != 0) {
                    timeout = 1;
                } else if (leido != esperado) {
                    if (errores[c] == 0u) {
                        f_dir[c] = dir;
                        f_leido[c] = leido;
                        f_esperado[c] = esperado;
                    }
                    errores[c]++;
                }
            }
    }

    todo_bien = !timeout;
    if (timeout) {
        print_string("BUSY no bajo: revisar SOC.v (cs[4]) y el reset\r\n");
    } else {
        for (uint32_t c = 0u; c < N_MEM; c++) {
            print_string("Memoria ");
            putchar((int)('0' + c));
            print_string(" (CE");
            putchar((int)('1' + c));
            print_string("): ");
            if (errores[c] == 0u) {
                print_string("PASS\r\n");
            } else {
                todo_bien = 0;
                print_string("FAIL, 0x");
                print_hex_digits(errores[c], 2);
                print_string(" errores; 1o en 0x");
                print_hex(f_dir[c]);
                print_string(": leido 0x");
                print_hex(f_leido[c]);
                print_string(", esperado 0x");
                print_hex(f_esperado[c]);
                print_string("\r\n");
            }
        }
    }
    print_string(todo_bien ? "SPIRAM: PASS\r\n" : "SPIRAM: FAIL\r\n");

    /* Despues del texto: putchar() reescribe UART_CTRL y apagaria el LED. */
    if (todo_bien) {
        UART_CTRL_REG = UART_LED;
        for (;;)
            ;
    }
    for (;;) {
        UART_CTRL_REG = UART_LED;
        esperar(PARPADEO);
        UART_CTRL_REG = 0u;
        esperar(PARPADEO);
    }
}
