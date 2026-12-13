/* spiram_stress.c: prueba de esfuerzo de la SPI-RAM como RAM de KUBIX.
 *
 * spiram_test.c hace pocos accesos (unas 300 palabras). Los juegos hacen
 * decenas de miles al arrancar (.bss, .data, pila, arreglos). Este programa
 * repite rondas largas para ver si la memoria falla con mucho uso:
 *   1. palabras: escribe 0x000400-0x01EFFC (31488 palabras, ~123 KB) con un
 *      patron que cambia en cada ronda, y las lee todas;
 *   2. bytes: escribe 2 KB byte a byte (sb: lectura-mezcla-escritura en
 *      spiram_mem) y lee las palabras.
 * Por cada ronda imprime una linea con los errores y la primera direccion
 * que fallo (lo esperado y lo leido), y despues "STRESS: PASS" o
 * "STRESS: FAIL" (acumulado desde el arranque).
 *
 * La pila queda por encima de 0x01F000 (crt0_min.S: sp = 0x20000).
 * Baremetal, sin .data ni .bss, sin mul/div (rv32i), como spiram_test.c.
 *   make -f Makefile.boot PROG=spiram_stress     # -> spiram_stress.bin
 */
#include <stdint.h>

#define UART_BASE 0x00400000u
#define UART_DATA (*(volatile uint32_t *)(UART_BASE + 0x08u))
#define UART_CTRL (*(volatile uint32_t *)(UART_BASE + 0x10u))
#define TX_WR   (1u << 0)
#define TX_BUSY (1u << 9)

#define INI 0x00000400u   /* inicio de la zona de palabras */
#define FIN 0x0001F000u   /* fin (excluido); la pila esta por encima */
#define B0  0x00010000u   /* zona de bytes: 2 KB */
#define B1  0x00010800u

static void putc_uart(char c)
{
    while (UART_CTRL & TX_BUSY)
        ;
    UART_DATA = (uint32_t)(uint8_t)c;
    UART_CTRL = TX_WR;
    UART_CTRL = 0;
    while (UART_CTRL & TX_BUSY)
        ;
}

static void puts_uart(const char *s)
{
    while (*s)
        putc_uart(*s++);
}

static void hex_uart(uint32_t v)
{
    for (int i = 28; i >= 0; i -= 4)
        putc_uart("0123456789ABCDEF"[(v >> i) & 15u]);
}

/* xorshift: solo desplazamientos y xor (no hay mul en rv32i) */
static uint32_t patron(uint32_t a, uint32_t s)
{
    uint32_t x = a ^ s;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    return x;
}

static void informe(const char *que, uint32_t errs, uint32_t dir,
                    uint32_t esp, uint32_t leido)
{
    puts_uart(que);
    if (!errs) {
        puts_uart(" OK");
        return;
    }
    puts_uart(" MAL 0x");
    hex_uart(errs);
    puts_uart(" (primera @");
    hex_uart(dir);
    puts_uart(" esp ");
    hex_uart(esp);
    puts_uart(" leido ");
    hex_uart(leido);
    puts_uart(")");
}

int main(void)
{
    uint32_t semilla = 0x2545F491u, ronda = 0u, total = 0u;

    puts_uart("\r\nSPI-RAM: prueba de esfuerzo (0x000400-0x01EFFC)\r\n");

    for (;;) {
        uint32_t errs = 0u, dir = 0u, esp = 0u, leido = 0u;
        ronda++;

        /* 1. palabras */
        for (uint32_t a = INI; a < FIN; a += 4u)
            *(volatile uint32_t *)a = patron(a, semilla);
        for (uint32_t a = INI; a < FIN; a += 4u) {
            uint32_t v = *(volatile uint32_t *)a;
            uint32_t e = patron(a, semilla);
            if (v != e) {
                if (!errs) { dir = a; esp = e; leido = v; }
                errs++;
            }
        }
        puts_uart("ronda 0x");
        hex_uart(ronda);
        puts_uart(":");
        informe(" palabras", errs, dir, esp, leido);
        total += errs;

        /* 2. bytes (sb) */
        errs = 0u;
        for (uint32_t a = B0; a < B1; a++)
            *(volatile uint8_t *)a = (uint8_t)(a ^ semilla);
        for (uint32_t a = B0; a < B1; a += 4u) {
            uint32_t v = *(volatile uint32_t *)a;
            uint32_t e = 0u;
            for (uint32_t k = 0u; k < 4u; k++)
                e |= (uint32_t)(uint8_t)((a + k) ^ semilla) << (8u * k);
            if (v != e) {
                if (!errs) { dir = a; esp = e; leido = v; }
                errs++;
            }
        }
        informe(" bytes", errs, dir, esp, leido);
        total += errs;

        puts_uart(total ? "\r\nSTRESS: FAIL\r\n" : "\r\nSTRESS: PASS\r\n");
        semilla = patron(semilla, ronda);
    }
    return 0;
}
