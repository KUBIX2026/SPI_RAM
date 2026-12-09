# SPIRAM_CTRL

Este espacio está reservado para la especificación de la información relevante del funcionamiento de la memoria RAM mediante protocolo `SPI`. 

![RAM Type Differentiation](../Images/RAM%20type%20description.png)

Con base en esta imagen se puede determinar el tipo de módulo con el que se va a trabajar, y en consecuencia, empezar la creación de su diagrama.
En este sistema la memoria `RAM` va a trabajar como almacenador de información referente a variables de ejecución de algún programa. 

# Consideraciones. 

1. La información relevante del protocolo se encuentra en [Protocolo SPI](../spiram_ctrl/SPI%20Protocol.md)
2. La memoria `RAM` es un dispositivo externo y no es parte de la `FPGA`, sin embargo, el controlador que se desarrolla sí está en la `FPGA`. Se hace necesaria la aclaración para denotar que existen dos dominios; `BUS LOCAL` (lado `CPU`) que trabaja con el reloj del sistema generado por el oscilador de cristal y `BUS EXTERNO` (lado periféricos) que trabaja con un reloj independiente comandado por el protocolo -`SPI` en nuestro caso- con base en la capacidad del periférico en cuestión.
3. El dispositivo que se va a usar consiste en una `RAM` `QUAD-SPI` (para más información respecto a cómo funciona esto remitirse a [Protocolo SPI](/SPI%20Protocol.md). Consiste en un chip [`HCS138`](../Datasheets/SN74HCS138.pdf) (05EG3/M8K3) y 4 memorias [`APS6404L-3SQ`](../Datasheets/APS6404L_3SQR.pdf). Con base en las especificaciones de estos dispositivos el modo de operación SPI seleccionado es el `MODO 0`.

## Especificaciones Técnicas

Un vistazo rápido de los datos presentes en los datasheets pero relevantes para el controlador se muestran en las tablas. 

### Componentes de Memoria

| Componente | Parámetro Técnico | Valor / Especificación | Relevancia para el Controlador Verilog / FPGA |
| :--- | :--- | :--- | :--- |
| **Memoria PSRAM**<br>(`APS6404L-3SQR`)<br>*(4 integrados)* | **Organización / Capacidad** | $64\text{ Mbit}$ ($8\text{ MB}$) por chip.<br>Total conjunto ($4 \times 8\text{ MB}$): **$32\text{ MB}$** ($256\text{ Mbit}$).  | Determina el tamaño total del mapa de memoria ($A[24:0]$) que el decodificador de la CPU debe direccionar. |
| | **Tensión de Trabajo ($V_{DD}$)** | $2.7\text{ V}$ a $3.6\text{ V}$ ($3.3\text{ V}$ nominal). | Define el nivel lógico de los I/O de la FPGA (`LVCMOS33`). Si la FPGA usa $1.8\text{ V}$ o $2.5\text{ V}$, requiere adaptación de nivel (*Level Shifter*). |
| | **Frecuencia de Reloj ($SCLK$)** | **Hasta $84\text{ MHz}$** en modo *Linear Burst* (cruza fronteras de página de $1\text{ KB}$).<br>**Hasta $133\text{ MHz}$** en *32-Byte Wrapped Burst* (a $3.0\text{ V}$). | El divisor de reloj o *Clock Enable* en Verilog debe garantizar que $SCLK \le 84\text{ MHz}$ para operaciones de ráfaga lineal continua.|
| | **Protocolo e Interfaz** | SPI ($1\times \text{I/O}$) / QPI Quad-SPI ($4\times \text{I/O}$, $SIO[3:0]$). | La FSM en Verilog debe manejar transiciones entre $1\text{ bit/ciclo}$ (comando) y $4\text{ bits/ciclo}$ (dirección/datos en QSPI). |
| | **Gestión de Refresco** | Automático e Interno (*Self-Managed PSRAM*).  | **Ventaja crítica:** No se necesita implementar un controlador DRAM con ciclos de refresco periódicos en Verilog; la memoria se comporta como SRAM estática.  |
| | **Límite $t_{CEM}$ (Burst Duration)** | Máximo $\approx 4\mu\text{s}$ a $8\mu\text{s}$ con `CE#` activado continuo.  | La FSM debe desmarcar `CE#` (ponerlo en alto) tras completar un bloque de lectura/escritura para que la PSRAM ejecute su autorrefresco interno. |
| **Decodificador**<br>(`SN74HCS138`) | **Función** | Decodificador / Demultiplexor de 3 a 8 líneas con entradas Schmitt-Trigger. | Actúa como selector de chip (*Chip Select*) enviando la señal `CE#` activa en bajo ($0\text{ V}$) a cada uno de los 4 chips de memoria según las líneas de selección. |
| | **Tensión de Trabajo ($V_{CC}$)** | $2.0\text{ V}$ a $6.0\text{ V}$ ($3.3\text{ V}$ o $5.0\text{ V}$ típicamente). | Garantiza compatibilidad de voltaje directo con los niveles $3.3\text{ V}$ provenientes de los pines de la FPGA y las memorias. |
| | **Tiempo de Propagación ($t_{pd}$)** | $\approx 9\text{ ns}$ a $15\text{ ns}$ (dependiendo de $V_{CC}$). | **Latencia del controlador:** Se debeañadir esta demora en el análisis de tiempos (*Setup/Hold*) de la señal `CE#` que sale de la FPGA antes de iniciar la primera instrucción $SCLK$. |
| | **Entradas Schmitt-Trigger** | Tolerancia e inmunidad al ruido en los flancos de conmutación. | Elimina rebotes o ruidos indeseados en las líneas de control que selecciona la CPU antes de llegar a la PSRAM. |

---

## Mapeo de Selección de Chip (Decodificador `SN74HCS138`)

| Selección Verilog (`SEL[1:0]`) | Salida Activa `SN74HCS138` | Memoria Habilitada | Rango de Direcciones Hexadecimal ($32\text{ MB}$ Total) |
| :---: | :---: | :---: | :---: |
| `2'b00` | $Y_0$ (`0V` / Bajo) | `APS6404L` Chip 0 ($8\text{ MB}$) | `0x0000_0000` — `0x007F_FFFF`  |
| `2'b01` | $Y_1$ (`0V` / Bajo) | `APS6404L` Chip 1 ($8\text{ MB}$) | `0x0080_0000` — `0x00FF_FFFF`  |
| `2'b10` | $Y_2$ (`0V` / Bajo) | `APS6404L` Chip 2 ($8\text{ MB}$) | `0x0100_0000` — `0x017F_FFFF`  |
| `2'b11` | $Y_3$ (`0V` / Bajo) | `APS6404L` Chip 3 ($8\text{ MB}$) | `0x0180_0000` — `0x01FF_FFFF`  | 

## Mapeo físico del periférico

Partiendo del principio mencionado al inicio del documento, el dispositivo que se está trabajando es un periférico existente, por lo que es necesario visualizarlo. A continuación se muestra la imagen del dispositivo físico bajo el cual se está trabajando. 

<p align="center">
  <img src="../Images/Physical_Module.jpg" alt="SPI_RAM">
</p>

Con ello en mente, se aplicó ingeniería inversa para determinar las conexiones de cada uno de los pines tanto de las memorias `APS6404L-3SQ` como del decodificador principal `HCS138`. Para facilitar la visualización de las conexiones se realizó una codificación por colores independiente a la posteriormente expresada para los diagramas. Las flechas en los pines indican el flujo de la señal siendo dual en los canales correspondientes a la comunicación por QSPI y única en las demás líneas de control.

<p align="center">
  <img src="../Images/Diagramas SPI_RAM-Conexión memoria.drawio.svg" alt="SPI_RAM">
</p>


# Diagrama de flujo [IA asistido]

Con base en la información presente en [Protocolo SPI](/SPI#20Protocol.md) y referenciando el hardware disponible se puede establecer el flujo del proceso que debe realizar el controlador durante la comunicación con la `CPU` y la `RAM`.

## 🎨 Especificación del Código de Colores para Diagramas de flujo (Draw.io)

Para garantizar consistencia visual y facilitar la lectura técnica de los diagramas de flujo del controlador QSPI, se aplica la siguiente paleta semántica según el tipo y función de cada bloque:

| Categoría de Bloque | Color Sugerido (HEX) | Muestra | Propósito y Significado Técnico |
| :--- | :---: | :---: | :--- |
| **Inicio / Fin de Flujo** | `#2D3748` | ⬛ | Delimita los puntos de entrada y salida de las funciones, rutinas o sub-diagramas. |
| **Puntos de Decisión** | `#2B6CB0` | 🟦 | Resalta las evaluaciones de condiciones lógicas y bifurcaciones de control (`req == 1`, `WE == 1`, `t_CEM > 4us`). |
| **Acciones del Bus SIO / Protocolo** | `#276749` | 🟩 | Identifica la transmisión activa de comandos, direcciones o datos hacia/desde las PSRAM (`0x35`, `0x03`, `0x02`). |
| **Control Interno y Registros** | `#1A202C` | ⬛ | Indica operaciones internas de la FPGA, como registro de buses, decodificación para `SEL[1:0]` o manejo de $CS$\#. |
| **Pausas de Seguridad / Alertas** | `#C05621` | 🟧 | Reservado exclusivamente para la interrupción de $t_{\text{CEM}}$ (pausa de $50\text{ ns}$ para autorrefresco de memoria). |

<p align="center">
  <img src="../Images/SPI_RAM.svg" alt="SPI_RAM">
</p>

1. **Óvalos (`Inicio / Reset`):** Indican el arranque del hardware desde que la FPGA recibe alimentación o una señal de reset.
2. **Rectángulos (`Procesos`):**
   * **`Configurar / Transmitir QPI`:** Ocurren una sola vez al encender el sistema para pasar las memorias a modo de 4 bits.
   * **`Decodificar bits A[24:23]`:** Transforma la dirección de la CPU en las señales `SEL[1:0]` que van hacia el `SN74HCS138`.
   * **`El SN74HCS138 baja la línea CS#`:** Habilita el chip de memoria correcto *antes* de enviar la dirección y los datos.
3. **Rombos (`Decisiones`):**
   * **`¿CPU solicita acceso?`:** Evalúa si la CPU colocó una dirección válida asignada a la RAM.
   * **`¿Tipo de operación?`:** Divide el camino entre el ciclo de escritura directa o el ciclo de lectura (que requiere *Dummy Cycles* de espera antes de capturar el dato).
   * **`¿Límite t_CEM excedido?`:** Verifica si la transferencia fue demasiado larga para liberar `CE#` y permitir que la memoria se autorrefresque.
  
## Diagramas de funciones 

Puesto que algunas de las funciones requieren de explicación adicional respecto a lo que se indica en el diagrama principal, las versiones ampliadas (con misma codificación de colores) se muestran a continuación).

### Configuración 1-bit SPI

<p align="center">
  <img src="../Images/Configurar%20controlador%20en%20modo%201-bit%20SPI.svg" alt="Configurar controlador en modo 1-bit SPI">
</p>

### Transmisión comando habilitación Q-SPI

<p align="center">
  <img src="../Images/Transmitir%20comando%20de%20habilitación%20Quad-SPI%200x35%20por%20SIO0.svg" alt="Transmitir comando de habilitación Quad-SPI 0x35 por SIO0">
</p>

### Configuración bus interno a 4-bit SPI

<p align="center">
  <img src="../Images/Establecer%20bus%20interno%20en%20modo%204-bits%20_%20QPI.svg" alt="Establecer bus interno en modo 4-bits _ QPI">
</p>

# Diagrama de bloques [IA asistido]

Con base en la información presentada en el diagrama de flujo previo, se hace el diagrama de bloques correspondiente a dicho sistema. 

## Código de Colores diagramas de bloques Draw.io

Igual que en el punto anterior, para facilitar la visualización de los "dominios" presentes en el funcionamiento de este controlador, se dividen entre distintos colores como se muestra a continuación: 


| Dominio / Componente | Color Sugerido (HEX) | Muestra | Descripción y Señales Agrupadas |
| :--- | :---: | :---: | :--- |
| **Núcleo del Controlador (RTL)** | `#2D3748` | ⬛ | Bloque central de la caja negra que representa la lógica secuencial y la FSM dentro de la FPGA. |
| **Dominio del Procesador** | `#2B6CB0` | 🟦 | Agrupa todas las líneas de control y buses hacia la CPU (`clk_i`, `rst_i`, `addr_i [24:0]`, `data_wr_i`, `data_rd_o`, `we_i`, `req_i`, `ack_o`). |
| **Dominio de Memoria Física** | `#276749` | 🟩 | Identifica las líneas de alta velocidad orientadas al bus de las PSRAM (`sclk_o`, `sio_io [3:0]`). |
| **Dominio de Decodificación** | `#DD6B20` | 🟧 | Señala las líneas de selección hacia el exterior para el decodificador `SN74HCS138` (`sel_o [1:0]`, `ce_n_o`). |

Un vistazo inicial de las conexiones del controlador entre los demás elementos de la FPGA se representa con el diagrama a continuación. Cabe aclarar que este diagrama no es detallado, así que requiere la ampliación detallada del controlador.

Con ayuda de la documentación existente del procesador, se crea el diagrama de caja negra del controlador `spiram_ctrl`, que también contempla las conexiones con la interfaz de los periféricos controlados; decodificador y memoria: 

<p align="center">
  <img src="../Images/Blackbox.svg" alt="Blackbox spiram_ctrl">
</p>

A continuación se detalla la nomenclatura asignada a cada una de las líneas y buses de Entrada/Salida que componen la interfaz externa del controlador QSPI, agrupadas por su dominio funcional:

## 1. Interfaz con el Procesador (Dominio CPU)
| Nombre de Señal | Tipo / Ancho | Dirección | Descripción Funcional |
| :--- | :---: | :---: | :--- |
| `wdata` | 32 bit | Entrada | Bus de datos de escritura enviados por el procesador hacia el controlador. |
| `cs` | 1 bit | Entrada | Bandera de solicitud de acceso (*Strobe* o petición activa de la CPU). |
| `addr` | 25 bits `[24:0]` | Entrada | Bus de direcciones completo de la CPU para direccionar el espacio de memoria. |
| `clk` | 1 bit | Entrada | Reloj maestro del sistema (proveniente de la FPGA). |
| `wr` | 1 bit | Entrada | Bandera para indicar orden de escritura al controlador desde el procesador. |
| `wbusy` | 1 bit | Salida | Bandera para indicar al procesador proceso de ecritura en curso `WAIT`. |
| `rd` | 1 bit | Entrada | Bandera para indicar orden de lectura al controlador desde el procesador `WAIT`. |
| `rbusy` | 1 bit | Salida | Bandera para indicar al procesador proceso de lectura en curso. |
| `reset` | 1 bit | Entrada | Señal de reinicio global (Reset) del sistema. |
| `rdata` | 32 bit | Salida | Señal con los datos ensamblados del controlador hacia CPU. |

## 2. Interfaz con el Decodificador y Selección (Dominio de Direccionamiento)
| Nombre de Señal | Tipo / Ancho | Dirección | Descripción Funcional |
| :--- | :---: | :---: | :--- |
| `sel_o` | 2 bits `[1:0]` | Salida | Bits superiores de dirección ($A[24:23]$) conectados a las entradas de selección del `SN74HCS138`. |
| `ce_n_o` | Líneas de habilitación | Salida | Líneas de selección de chip activas en bajo (`CS#`) habilitadas hacia el banco de memorias PSRAM. |

## 3. Interfaz con las Memorias Físicas (Dominio PSRAM)
| Nombre de Señal | Tipo / Ancho | Dirección | Descripción Funcional |
| :--- | :---: | :---: | :--- |
| `sclk_o` | 1 bit | Salida | Señal de reloj serial generada por el controlador para sincronizar la comunicación con la PSRAM. |
| `sio_io` | 4 bits `[3:0]` | Bidireccional | Bus Quad SIO (`SIO0`, `SIO1`, `SIO2`, `SIO3`) para la transferencia multiplexada de comandos, direcciones y datos. |


# **Paso a diagramas funcionales**

El primer paso para obtener el diagrama de bloques es, en esencia, la creación de los diagramas funcionales y de estado derivados del flujo principal planteado. A partir de esta sección se describe el comportamiento esperado del controlador como un conjunto de algoritmos con variables, asignaciones y condiciones. Es el paso del flujo de diseño según Gajski y pasa de la descripción del comportamiento de forma natural a una enfocada en términos de los datos. Se espera que la creación de estos diagramas permita la creación de los diagramas de estado y bloques del controlador. 

## Procesos concurrentes y subrutinas
 
El controlador es hardware: varias partes trabajan **al mismo tiempo**, todas con el mismo reloj `clk`. Por eso el comportamiento se organiza como lo hace Gajski en sus modelos de especificación (comportamientos secuenciales y concurrentes que se comunican mediante señales compartidas):
 
- **Procesos concurrentes.** Arrancan con el `reset` y corren siempre, en paralelo. Nadie los llama y nunca terminan. El controlador tiene tres:
 
| Proceso | Contenido |
|---|---|
| **P1 · principal** | INICIALIZACIÓN (una vez) y luego ACCESO (en bucle permanente), con todas sus subrutinas |
| **P2 · RELOJ** | Divisor que marca los medios periodos de SCLK |
| **P3 · VIGILANTE_CEM** | Vigilancia del tiempo máximo con CE# en bajo (`tCEM`) |
 
- **Subrutinas.** Pertenecen a P1: ESPERA, SERIAL, PAUSA_CEM, ACTIVAR_CHIP, LIBERAR_CHIP, DECODIFICACIÓN, DIRECCIONAMIENTO, ESCRITURA y LECTURA. Se llaman con parámetros, trabajan, y **retornan** (opcionalmente con un valor). Quien llama queda detenido hasta el retorno.
 
- **Señales compartidas.** Son la única forma en que los procesos se comunican. **Cada señal la escribe un solo proceso y la pueden leer varios.** Un proceso nunca llama a otro concurrente: escribe una señal y el otro la lee. En hardware, cada señal compartida es un registro o un cable.
 
El diagrama `0_PROCESOS` muestra los tres procesos y las señales que los conectan.
 
## Convenciones de los diagramas
 
**Encabezado (óvalo de inicio).** Declara todo lo que el diagrama usa y no crea:
 
| Campo | Significado |
|---|---|
| `NOMBRE(parámetros) → retorno` | Subrutina: lo que recibe de quien la llama y lo que le devuelve. |
| `PROCESO NOMBRE (Pn)` | Proceso concurrente: no tiene parámetros ni retorno. |
| `lee:` | Señales compartidas que el diagrama lee. |
| `escribe:` | Señales compartidas que el diagrama modifica. |
| `constantes:` | Constantes que usa (tabla de constantes). |
 
**Variables locales.** Se declaran en la primera caja. En los procesos, esa caja dice `valores de reset:`; en las subrutinas, `declaración:`. Las variables declaradas así conservan su valor entre llamadas; es el valor que toman con el `reset` del sistema.
 
**Otras convenciones:**
 
- **Caja con doble borde:** llamada a una subrutina. Incluye la asignación del valor devuelto cuando lo hay, por ejemplo `palabra = LECTURA(...)`. La llamada termina cuando la subrutina llega a su FIN.
- **Paralelogramo (entrada/salida):** caja que escribe o lee un **pin físico**. En hardware, cada señal de salida es un registro cuya salida está cableada al pin: escribir la variable *es* generar la señal en el pin, en ese mismo flanco de reloj. La caja indica entre paréntesis el pin y su efecto, por ejemplo `ce_n_o = 0 (→ pin G0# del 138: el 138 baja el CE# de la memoria sel_o)`. `→` indica una salida hacia el pin y `←` una lectura del pin.
- **Rombo con lazo "NO" sobre sí mismo:** espera a que **otro proceso** cambie una señal compartida. Entre paréntesis se indica qué proceso la escribe, por ejemplo `sclk_tick == 1 ? (lo escribe RELOJ)`.
- **Caja `esperar siguiente ciclo de clk`:** cierra el bucle de un proceso concurrente. Indica que el proceso repite su evaluación una vez por ciclo.
- **Cada caja equivale a un ciclo de `clk`.** Todo el controlador usa un único reloj del sistema (`clk`, 27 MHz, el oscilador de la tarjeta Tang Nano 9K).
 
**Qué pasa en hardware con las llamadas.** En los diagramas de estados, cada subrutina se convierte en una FSM que espera un pulso de inicio (`start`, `t_go`, `go_…`) y responde con un pulso de fin (`DONE`, `T_DONE`, `done_…`). Esas señales son la forma física de "llamar" y "retornar", por eso no aparecen en los diagramas funcionales.
 
**Excepción: subrutinas expandidas en línea.** `ACTIVAR_CHIP` y `LIBERAR_CHIP` no tienen FSM propia ni handshake. Sus pasos se implementan como estados dentro de la FSM que las llama (INICIALIZACIÓN, ACCESO o PAUSA_CEM), igual que si se hubieran escrito directamente en esa función. Es una técnica normal de síntesis: son subrutinas de 2 a 4 ciclos, un handshake les sumaría unos 2 ciclos por llamada, y `ce_n_o` ya es un registro que controlan esas tres FSM. Por eso no hay diagramas de estados para ellas.
 
## Supuestos de diseño
 
- **Cada transacción es de una palabra de 32 bits.** Cada lectura o escritura de la CPU es una transacción independiente: CE# baja, se transfiere una palabra y CE# sube. Una transacción dura entre 40 y 60 ciclos de `clk`, menos que el límite `tCEM`. Si en el futuro el controlador hace ráfagas largas, la verificación de `tCEM` debe moverse dentro de SERIAL.
- **Las escrituras parciales (byte o media palabra) se resuelven fuera del controlador.** Un adaptador entre la CPU y `spiram_ctrl` recibe la máscara de bytes de la CPU y hace lectura-modificación-escritura. El controlador siempre transfiere palabras completas y alineadas.
- **La liberación de `reset` garantiza VDD ≥ VDD_min.** El controlador no puede medir voltaje. Como la FPGA y las memorias comparten la alimentación de 3.3 V, si la FPGA ya está configurada y ejecutando lógica, la alimentación lleva tiempo estable.
- **`sel_o` solo cambia con `ce_n_o = 1`.** Con G0# en alto, el SN74HCS138 mantiene sus 8 salidas en alto. Cambiar `sel_o` con `ce_n_o = 0` generaría pulsos espurios en el CE# de otra memoria.
- **Orden de bytes.** La CPU (RISC-V) es *little-endian*: el byte de la dirección más baja está en `[7:0]`. La memoria transmite primero el byte de la dirección más baja, con el nibble alto primero. Por eso los datos se reordenan por bytes (`swap`) antes de enviar y después de recibir.
 
## Constantes
 
Todos los tiempos se convierten a ciclos de `clk` (27 MHz, periodo de 37.04 ns), redondeando siempre hacia arriba. Si cambia el reloj, solo hay que recalcular esta tabla: los algoritmos no cambian.
 
| Nombre | Valor | Origen | Significado |
|---|---|---|---|
| `T_PWR` | 4050 ciclos | APS6404L, tPU ≥ 150 µs | Espera de inicialización tras el encendido. |
| `T_DEC` | 2 ciclos | SN74HCS138, tpd ≤ 53 ns; APS6404L, tCSP ≥ 2.5 ns | Espera después de bajar `ce_n_o` para que el CE# llegue a la memoria antes del primer flanco de SCLK. |
| `T_CPH` | 2 ciclos | APS6404L, tCPH ≥ 18 ns, con margen por el 138 | Tiempo mínimo con CE# en alto entre dos ráfagas. |
| `T_RST` | 2 ciclos | APS6404L, tRST ≥ 50 ns | Tiempo después del comando Reset antes del siguiente comando. |
| `T_GAP` | 2 ciclos | máx(`T_CPH`, `T_RST`) | Espera entre comandos durante la inicialización. |
| `T_CEM_LIM` | 88 ciclos | APS6404L, tCEM = 4 µs (108 ciclos), menos la fase más larga (17) y el cierre (3) | Tiempo con CE# en bajo a partir del cual se solicita la pausa de refresco. |
| `DIV_H` | 1 ciclo | APS6404L, tCLK ≥ 11.9 ns | Duración de medio periodo de SCLK. Con 1, SCLK = 13.5 MHz (periodo de 74 ns). |
| `N_DUMMY` | 6 ciclos de SCLK | APS6404L, tabla 8.5 (`0xEB` en QPI) | Ciclos de espera de la lectura. |
| `OP_RD` | `0xEB` | APS6404L, tabla 8.5 | Opcode de lectura en QPI (*Fast Quad Read*). |
| `OP_WR` | `0x38` | APS6404L, tabla 8.5 | Opcode de escritura en QPI. |
| `CMD` | `{0x66, 0x99, 0x35}` | APS6404L, secciones 7, 10.3 y 12 | Comandos de inicialización: Reset Enable, Reset y Enter Quad Mode. |
| `TX`, `RX`, `DUMMY` | `00`, `01`, `10` | decisión de diseño | Operaciones de SERIAL: transmitir, recibir y ciclos de espera. |
 
`tCEM` vale 8 µs en las memorias de grado estándar y 4 µs en las de grado extendido. Se usa 4 µs como valor conservador.
 
## Mapa de pines
 
| Señal del controlador | Destino | Pin |
|---|---|---|
| `sel_o[0]` | SN74HCS138, A0 | 1 |
| `sel_o[1]` | SN74HCS138, A1 | 2 |
| `ce_n_o` | SN74HCS138, G0# | 4 |
| (fijo en la tarjeta) | SN74HCS138, A2 = 0, G1# = 0, G2 = 1 | 3, 5, 6 |
| `sclk_o` | 4 memorias, SCLK | 6 |
| `sio_io[0]` | 4 memorias, SI/SIO0 | 5 |
| `sio_io[1]` | 4 memorias, SO/SIO1 | 2 |
| `sio_io[2]` | 4 memorias, SIO2 | 3 |
| `sio_io[3]` | 4 memorias, SIO3 | 7 |
 
| `sel_o` | Salida del 138 (pin) | Línea | Memoria (CE#, pin 1) | Rango de direcciones |
|---|---|---|---|---|
| `00` | Y0 (15) | CE1 | (1) | `0x000_0000` – `0x07F_FFFF` |
| `01` | Y1 (14) | CE2 | (2) | `0x080_0000` – `0x0FF_FFFF` |
| `10` | Y2 (13) | CE3 | (3) | `0x100_0000` – `0x17F_FFFF` |
| `11` | Y3 (12) | CE4 | (4) | `0x180_0000` – `0x1FF_FFFF` |
 
# 0 · Procesos y señales compartidas
 
**Diagrama:** `0_PROCESOS`

<p align="center">
  <img src="../Images/GENERAL.svg" alt="GENERAL function diagram">
</p>
 
Muestra los tres procesos que arrancan con el `reset`, el reloj `clk` que comparten, y las señales con las que se comunican entre sí y con el exterior (CPU, memorias y decodificador).
 
| Señal | Ancho | La escribe (un solo proceso) | La leen | Valor de reset | Significado |
|---|---|---|---|---|---|
| `en` | 1 | P1 (SERIAL) | P2 (RELOJ) | 0 | Pide a RELOJ que genere `sclk_tick`. |
| `sclk_tick` | 1 | P2 (RELOJ) | P1 (SERIAL) | 0 | Pulso que autoriza el siguiente medio periodo de SCLK. |
| `ce_n_o` | 1 | P1 (INICIALIZACIÓN, ACTIVAR_CHIP, LIBERAR_CHIP) | P3 (VIGILANTE_CEM), SN74HCS138 (G0#) | 1 | Habilitación de la memoria seleccionada. |
| `t_cem` | 1 | P3 (VIGILANTE_CEM) | P1 (PAUSA_CEM) | 0 | CE# lleva demasiado tiempo en bajo. |
| `qpi` | 1 | P1 (INICIALIZACIÓN) | P1 (SERIAL) | 0 | Modo del bus: 0 = SPI, 1 = QPI. |
| `sel_o` | 2 | P1 (INICIALIZACIÓN, ACCESO) | SN74HCS138 (A1, A0) | `00` | Memoria seleccionada. |
| `sclk_o` | 1 | P1 (SERIAL) | memorias (pin 6) | 0 | Reloj hacia las memorias. |
| `sio_out` | 4 | P1 (SERIAL) | memorias (pines 5, 2, 3, 7), a través de `oe` | `0000` | Valor que el controlador pone en el bus. |
| `oe` | 4 | P1 (SERIAL) | buffers tri-estado de `sio_io` | `1111` | Por pin: 1 = sale `sio_out`, 0 = alta impedancia. |
| `sio_in` | 4 | memorias (pines `sio_io`) | P1 (SERIAL) | — | Valor presente en el bus. |
| `rdata` | 32 | P1 (ACCESO) | CPU | 0 | Palabra leída. |
| `wbusy`, `rbusy` | 1 + 1 | P1 (INICIALIZACIÓN, ACCESO) | CPU | 1, 1 | Escritura o lectura en curso; la CPU espera mientras valen 1. |
| `cs`, `rd`, `wr` | 1 + 1 + 1 | CPU | P1 (ACCESO) | — | Petición de acceso, de lectura y de escritura (pulsos de un ciclo). |
| `addr` | 25 | CPU | P1 (ACCESO) | — | Dirección solicitada. |
| `wdata` | 32 | CPU | P1 (ACCESO) | — | Dato que se va a escribir. |
| `reset` | 1 | sistema | P1, P2, P3 | — | Reinicio global. |
| `clk` | 1 | oscilador de 27 MHz de la Tang Nano 9K (llega por la interfaz de la CPU, que usa el mismo reloj) | P1, P2, P3 | — | Reloj único del sistema: todos los procesos avanzan con sus flancos de subida. |
 
`qpi` y las señales de los pines no comunican procesos entre sí: son estado de P1 que se conserva entre una subrutina y otra. Se declaran aquí para que tengan un único lugar de declaración con su valor de reset. Los valores de reset de `sclk_o`, `sio_out` y `oe` cumplen lo que exige el datasheet durante los 150 µs del encendido (SCLK en bajo y SIO[3:0] en bajo).
 
`ce_n_o`, `sel_o`, `wbusy` y `rbusy` las escriben varias subrutinas, pero todas pertenecen al mismo proceso (P1) y se ejecutan una después de otra. Por eso la regla de un solo escritor se cumple.
 
## Procesos concurrentes
 
### RELOJ (P2)

**Diagrama:** `1_RELOJ`

<p align="center">
  <img src="../Images/RELOJ.svg" alt="RELOJ function diagram">
</p>
 
**Finalidad.** Marca el ritmo del reloj de las memorias. Mientras `en = 1`, pone `sclk_tick` en 1 durante un ciclo de `clk` una vez por cada medio periodo de SCLK. SERIAL espera ese pulso para avanzar, y así la velocidad de SCLK se controla con una sola constante (`DIV_H`), sin tocar el algoritmo.
 
RELOJ no genera SCLK ni es un segundo reloj del circuito: todo el controlador sigue funcionando con `clk`, y SCLK es una salida que SERIAL pone en 0 o en 1. Así se evita tener dos dominios de reloj.
 
**Comunicación:** lee `en` (lo escribe SERIAL) y escribe `sclk_tick` (lo lee SERIAL). Con `en = 0`, el contador se mantiene en cero para que cada transferencia arranque alineada.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `en` | 1 | señal compartida (lee) | SERIAL (P1) | — | Activa la generación de pulsos. |
| `sclk_tick` | 1 | señal compartida (escribe) | — | SERIAL (P1) | Pulso de medio periodo. |
| `div_cnt` | 4 | local | — | solo RELOJ | Ciclos de `clk` dentro del medio periodo actual. |
| `DIV_H` | — | constante | tabla de constantes | — | Ciclos de `clk` por medio periodo de SCLK. |
 
### VIGILANTE_CEM (P3)
 
**Diagrama:** `3_VIGILANTE_CEM`

<p align="center">
  <img src="../Images/VIGILANTE_CEM.svg" alt="VIGILANTE_CEM method">
</p>
 
**Finalidad.** Vigila el límite `tCEM` del datasheet: el CE# de una memoria no puede permanecer en bajo más de 4 µs, porque eso bloquea su refresco interno y corrompe los datos. VIGILANTE_CEM cuenta cuántos ciclos lleva `ce_n_o` en bajo y pone `t_cem = 1` al llegar a `T_CEM_LIM`. Cada vez que `ce_n_o` sube, el contador vuelve a cero.
 
No detiene nada por sí mismo: solo avisa. Quien actúa es PAUSA_CEM, que lee `t_cem`.
 
**Comunicación:** lee `ce_n_o` (lo escribe P1) y escribe `t_cem` (lo lee PAUSA_CEM).
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `ce_n_o` | 1 | señal compartida (lee) | P1 (INICIALIZACIÓN, ACCESO, PAUSA_CEM) | — | Estado del CE#: 1 = inactivo, 0 = activo. |
| `t_cem` | 1 | señal compartida (escribe) | — | PAUSA_CEM (P1) | Aviso de límite alcanzado. |
| `cem_cnt` | 7 | local | — | solo VIGILANTE_CEM | Ciclos que lleva CE# en bajo. |
| `T_CEM_LIM` | — | constante | tabla de constantes | — | Límite de ciclos con CE# en bajo. |

## Subrutinas de uso común
 
### ESPERA
 
**Diagrama:** `2_ESPERA`

<p align="center">
  <img src="../Images/ESPERA.svg" alt="ESPERA method">
</p>
 
**Finalidad.** Detiene a quien la llama durante `T` ciclos de `clk`. Garantiza los tiempos mínimos que exigen el datasheet de la memoria y el del decodificador. No lee ni escribe señales compartidas.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `T` | 12 | parámetro | quien llama | — | Ciclos que se deben esperar. |
| `cnt_t` | 12 | local | — | solo ESPERA | Ciclos transcurridos. |
 
| Llamada desde | Llamada | Para qué |
|---|---|---|
| INICIALIZACIÓN | `ESPERA(T_PWR)` | Esperar los 150 µs del encendido. |
| ACTIVAR_CHIP | `ESPERA(T_DEC)` | Dejar que el CE# llegue a la memoria (propagación del 138). |
| LIBERAR_CHIP | `ESPERA(T)`, con `T_GAP` (desde INICIALIZACIÓN) o `T_CPH` (desde ACCESO y PAUSA_CEM) | Mantener CE# en alto el tiempo mínimo: entre comandos, antes de la siguiente transacción o durante el refresco. |
 
### SERIAL
 
**Diagrama:** `4_SERIAL`

<p align="center">
  <img src="../Images/SERIAL.svg" alt="SERIAL method">
</p>
 
**Finalidad.** Es la única subrutina que mueve bits por los pines hacia y desde las memorias:
 
- **Registro y desplazamiento:** guarda el dato en `sr` (32 bits, alineado a la izquierda) y lo desplaza en cada ciclo de SCLK, 1 bit en modo SPI o 4 bits (un nibble) en modo QPI.
- **Transmisión y recepción:** saca por los pines la parte alta de `sr` o mete por la derecha lo que llega desde la memoria. Al terminar una recepción, `sr` contiene la palabra recibida y **la devuelve** a quien llamó.
- **Tri-estado:** decide con `oe` qué pines maneja el controlador. Al transmitir los toma; al recibir o en los ciclos de espera, los libera para que la memoria los maneje.
- **Activación del reloj:** pone `en = 1` al empezar, para que RELOJ genere `sclk_tick`, y `en = 0` al terminar, para detenerlo.
 
Respeta el modo SPI 0 de la memoria: el dato se coloca mientras SCLK está en bajo y se lee en el flanco de subida. El último medio periodo devuelve SCLK a 0, su estado de reposo.
 
`RX` y `DUMMY` hacen lo mismo dentro de SERIAL (bus libre, desplazar lo que llegue). La diferencia está en quien llama: después de `RX` usa el valor devuelto, y después de `DUMMY` lo ignora. En `TX` el valor devuelto tampoco se usa.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `dir` | 2 | parámetro | quien llama | — | Operación: `TX`, `RX` o `DUMMY`. |
| `dato` | 32 | parámetro | quien llama | — | Valor que se transmite, alineado a la izquierda. Solo se usa en `TX`. |
| `ciclos` | 4 | parámetro | quien llama | — | Duración de la transferencia en ciclos de SCLK. |
| `sr` | 32 | retorno | — | quien llama | Registro de desplazamiento; al terminar contiene lo recibido. |
| `cnt` | 4 | local | — | solo SERIAL | Ciclos de SCLK transcurridos. |
| `qpi` | 1 | señal compartida (lee) | INICIALIZACIÓN | — | Modo del bus. |
| `sclk_tick` | 1 | señal compartida (lee) | RELOJ (P2) | — | Autoriza el siguiente medio periodo. |
| `sio_in` | 4 | señal compartida (lee) | pines `sio_io` | — | Valor presente en el bus. |
| `en` | 1 | señal compartida (escribe) | — | RELOJ (P2) | Activa o detiene la generación de `sclk_tick`. |
| `sclk_o` | 1 | señal compartida (escribe) | — | memorias (pin 6) | Reloj hacia las memorias. |
| `sio_out` | 4 | señal compartida (escribe) | — | pines `sio_io` | Valor que el controlador pone en el bus. |
| `oe` | 4 | señal compartida (escribe) | — | buffers tri-estado | Qué pines maneja el controlador. |
| `TX` | 2 | constante | tabla de constantes | — | Operación de envío. |
 
**Cómo se desplazan los bits.** En `sr = {sr[27:0], sio_in[3:0]}`, los índices se aplican al valor de `sr` **de ese ciclo**, que cambia en cada vuelta:
 
- `sr[27:0]`, los 28 bits de abajo, pasan a la parte alta del resultado: todo `sr` **sube 4 posiciones**.
- `sr[31:28]`, los 4 bits más significativos, se **descartan**: son los que salieron al bus medio periodo antes con `sio_out = sr[31:28]`.
- `sio_in[3:0]`, lo que hay en el bus, **entra por los 4 bits menos significativos**.
 
En modo SPI ocurre lo mismo con 1 bit: `sr = {sr[30:0], sio_in[1]}` sube 1 posición y entra el bit de SIO1.
 
Ejemplo de recepción: la memoria envía los bytes `0x12`, `0x34`, `0x56` y `0x78` (direcciones A a A+3), un nibble por ciclo y con el nibble alto primero:
 
| Ciclo de SCLK | Entra por `sio_in` | `sr` después del flanco de subida |
|---|---|---|
| 1 | `1` | `0x0000_0001` |
| 2 | `2` | `0x0000_0012` |
| 3 | `3` | `0x0000_0123` |
| 4 | `4` | `0x0000_1234` |
| 5 | `5` | `0x0001_2345` |
| 6 | `6` | `0x0012_3456` |
| 7 | `7` | `0x0123_4567` |
| 8 | `8` | `0x1234_5678` |
 
Ejemplo de transmisión del opcode `0xEB` (`sr = 0xEB00_0000`): en el ciclo 1 sale `E` (`sr[31:28]`) y `sr` pasa a `0xB000_000x`; en el ciclo 2 sale `B`.
 
**Qué significa `ciclos`.** El tercer parámetro cuenta **ciclos de SCLK**, no bits ni bytes. En cada ciclo se mueve 1 bit (SPI) o 4 bits (QPI):
 
| Llamada | `ciclos` | Bits por ciclo | Bits transferidos |
|---|---|---|---|
| Comando de INICIALIZACIÓN (SPI) | 8 | 1 | 8 (un comando) |
| Opcode (QPI) | 2 | 4 | 8 |
| Dirección (QPI) | 6 | 4 | 24 |
| Ciclos de espera de la lectura | 6 | — | 0 (el bus queda libre) |
| Datos de escritura o de lectura (QPI) | 8 | 4 | 32 (una palabra) |
 
El bus hacia la memoria tiene 4 bits, así que una palabra de 32 bits viaja en 8 ciclos, tanto al escribir como al leer. Hacia la CPU, en cambio, la palabra se entrega completa en paralelo y en un solo ciclo (`rdata = palabra`).
 
**Valores de `oe`:**
 
| Situación | `oe[3:0]` |
|---|---|
| Encendido (valor de reset) | `1111` con `sio_out = 0000` (pines en bajo) |
| Transmisión en SPI | `0001` (solo SIO0; SIO1 es la salida de la memoria) |
| Transmisión en QPI | `1111` |
| Recepción, ciclos de espera y reposo | `0000` |
 
| Llamada desde | Llamada | Para qué |
|---|---|---|
| INICIALIZACIÓN | `SERIAL(TX, {CMD[k], 24'b0}, 8)` | Enviar Reset Enable, Reset y Enter Quad Mode en modo SPI. |
| ACCESO | `SERIAL(TX, {OP, 24'b0}, 2)` | Enviar el opcode de lectura o escritura. |
| DIRECCIONAMIENTO | `SERIAL(TX, {A, 8'b0}, 6)` | Enviar la dirección de 24 bits. |
| ESCRITURA | `SERIAL(TX, palabra_tx, 8)` | Enviar la palabra de la CPU a la memoria. |
| LECTURA | `SERIAL(DUMMY, 32'b0, N_DUMMY)` | Generar los ciclos de espera de la lectura. |
| LECTURA | `rx = SERIAL(RX, 32'b0, 8)` | Recibir la palabra desde la memoria. |
| PAUSA_CEM | `SERIAL(TX, {OP, 24'b0}, 2)` | Reenviar el opcode después del refresco. |
| PAUSA_CEM | `SERIAL(DUMMY, 32'b0, N_DUMMY)` | Repetir los ciclos de espera después del refresco (solo en lectura). |
 
### PAUSA_CEM
 
**Diagrama:** `11_PAUSA_CEM`

<p align="center">
  <img src="../Images/PAUSA_CEM.svg" alt="PAUSA_CEM method">
</p>
 
**Finalidad.** Actúa cuando VIGILANTE_CEM avisa que CE# lleva demasiado tiempo en bajo. Pausa la transacción para que la memoria refresque y luego la deja lista para continuar donde iba.
 
Al subir CE#, la memoria termina el comando activo y olvida el opcode y la dirección (datasheet, sección 8.6). Por eso, después del refresco, PAUSA_CEM vuelve a enviar el encabezado: opcode, dirección y, en lectura, los ciclos de espera. Cuando retorna, quien la llamó continúa con su fase de datos.
 
1. Lee `t_cem`. Si vale 0, retorna de inmediato.
2. Llama a `LIBERAR_CHIP(T_CPH)`: CE# sube, la memoria termina el comando y refresca, y VIGILANTE_CEM (que lee `ce_n_o`) reinicia su cuenta.
3. Llama a `ACTIVAR_CHIP()`: vuelve a activar la misma memoria, porque `sel_o` no se modificó.
4. Reenvía el opcode y la dirección.
5. Si es lectura (`we_r = 0`), repite los ciclos de espera.
 
Se llama justo antes de cada fase de datos, que es la más larga, y nunca a la mitad de una fase. Así no quedan datos a medio enviar. No tiene variables locales.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `OP` | 8 | parámetro | ESCRITURA, LECTURA (desde ACCESO) | SERIAL (en la llamada) | Opcode de la transacción en curso. |
| `addr_r` | 25 | parámetro | ESCRITURA, LECTURA (desde ACCESO) | DIRECCIONAMIENTO (en la llamada) | Dirección de la transacción en curso. |
| `we_r` | 1 | parámetro | ESCRITURA, LECTURA (desde ACCESO) | — | 1 = escritura, 0 = lectura. Decide si se repiten los ciclos de espera. |
| `t_cem` | 1 | señal compartida (lee) | VIGILANTE_CEM (P3) | — | Aviso de límite alcanzado. |
| `T_CPH`, `N_DUMMY`, `TX`, `DUMMY` | — | constantes | tabla de constantes | LIBERAR_CHIP, SERIAL (en las llamadas) | Tiempos y operaciones. |
 
PAUSA_CEM ya no escribe `ce_n_o` directamente: lo hace a través de `LIBERAR_CHIP` y `ACTIVAR_CHIP`.
 
| Llamada desde | Momento | Para qué |
|---|---|---|
| ESCRITURA | antes de enviar los 8 nibbles de datos | Evitar que la fase de datos exceda `tCEM`. |
| LECTURA | después de los ciclos de espera, antes de recibir los 8 nibbles de datos | Evitar que la fase de datos exceda `tCEM`. |

### ACTIVAR_CHIP y LIBERAR_CHIP
 
**Diagramas:** `12_ACTIVAR_CHIP` y `13_LIBERAR_CHIP`

<p align="center">
  <img src="../Images/ACTIVAR_CHIP.svg" alt="ACTIVAR_CHIP function">
  <img src="../Images/LIBERAR_CHIP.svg" alt="LIBERAR_CHIP function">
</p>
 
**Finalidad.** Concentran en un solo lugar la comunicación física con el SN74HCS138 a través de su pin G0# (`ce_n_o`), con los tiempos que exigen los datasheets:
 
- **`ACTIVAR_CHIP()`** baja `ce_n_o` (pin G0#): el 138 baja el CE# de la memoria que indica `sel_o`. Después espera `T_DEC` para cubrir la propagación del 138; al retornar, la memoria está activa.
- **`LIBERAR_CHIP(T)`** sube `ce_n_o`: el CE# sube, la memoria termina el comando en curso y VIGILANTE_CEM reinicia su cuenta. Después espera `T` con CE# en alto (`T_GAP` entre comandos de la inicialización, `T_CPH` entre transacciones o durante el refresco).
 
**Precondición de `ACTIVAR_CHIP`:** `ce_n_o = 1` y `sel_o` ya contiene la memoria elegida. La selección (`sel_o = chip` o `sel_o = sel`) la hace quien llama, en una caja de pin propia, siempre con CE# en alto; así nunca cambian A1/A0 con el 138 habilitado. Cuando una memoria se reactiva sin cambiar de chip (los tres comandos de la inicialización o la reanudación de PAUSA_CEM), basta con llamar de nuevo a `ACTIVAR_CHIP()`.
 
Las dos se **expanden en línea**: no tienen FSM propia (ver la excepción en las convenciones).
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `T` (solo LIBERAR_CHIP) | 12 | parámetro | quien llama | ESPERA (en la llamada) | Tiempo mínimo con CE# en alto. |
| `ce_n_o` | 1 | señal compartida (escribe) | — | VIGILANTE_CEM (P3), SN74HCS138 G0# (pin 4) | Habilitación de la memoria seleccionada. |
| `T_DEC` (solo ACTIVAR_CHIP) | — | constante | tabla de constantes | ESPERA (en la llamada) | Propagación del 138. |
 
| Llamada desde | Llamada | Para qué |
|---|---|---|
| INICIALIZACIÓN | `ACTIVAR_CHIP()` | Activar la memoria `chip` antes de cada comando. |
| INICIALIZACIÓN | `LIBERAR_CHIP(T_GAP)` | Terminar cada comando y separar el siguiente. |
| ACCESO | `ACTIVAR_CHIP()` | Activar la memoria `sel` al empezar la transacción. |
| ACCESO | `LIBERAR_CHIP(T_CPH)` | Terminar la transacción. |
| PAUSA_CEM | `LIBERAR_CHIP(T_CPH)` | Permitir el refresco de la memoria. |
| PAUSA_CEM | `ACTIVAR_CHIP()` | Reactivar la misma memoria para continuar. |

## Etapas del proceso principal (P1)
 
### INICIALIZACIÓN (etapa 1)
 
**Diagrama:** `5_INICIALIZACION`

<p align="center">
  <img src="../Images/INICIALIZACIÓN.svg" alt="INICIALIZACIÓN function">
</p>

**Finalidad.** Prepara las cuatro memorias desde el encendido hasta dejarlas en modo QPI y listas para recibir peticiones de la CPU.
 
Las memorias arrancan en modo SPI estándar. Según el datasheet, necesitan 150 µs con CE# en alto, SCLK en bajo y SIO en bajo, y después un reset por software antes de usarse. La secuencia es:
 
1. Esperar a que se libere `reset`, lo que garantiza que la alimentación es estable.
2. Esperar 150 µs una sola vez. Con `ce_n_o = 1`, el decodificador mantiene en alto los CE# de las cuatro memorias, así que las cuatro cumplen esta espera al mismo tiempo.
3. Para cada memoria, una por una (el decodificador solo activa una a la vez): enviar Reset Enable (`0x66`), Reset (`0x99`) y Enter Quad Mode (`0x35`), cada uno en su propia ventana de CE# y separados por `T_GAP`.
4. Pasar el bus a modo QPI (`qpi = 1`), liberar a la CPU (`wbusy = rbusy = 0`) y continuar con ACCESO.
 
La memoria no confirma la recepción de los comandos. El cambio de modo se asume después de enviar `0x35`. Mientras dura la inicialización, `wbusy` y `rbusy` están en 1, así que la CPU no puede hacer peticiones antes de que las memorias estén listas.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `reset` | 1 | señal compartida (lee) | sistema | — | Su liberación indica que VDD es estable. |
| `wbusy`, `rbusy` | 1 + 1 | señal compartida (escribe) | — | CPU | Mantienen a la CPU en espera hasta terminar. |
| `ce_n_o` | 1 | señal compartida (escribe) | — | VIGILANTE_CEM (P3), SN74HCS138 G0# (pin 4) | Habilitación de la memoria seleccionada. |
| `sel_o` | 2 | señal compartida (escribe) | — | SN74HCS138 A1 y A0 (pines 2 y 1) | Memoria seleccionada. |
| `qpi` | 1 | señal compartida (escribe) | — | SERIAL | Modo del bus. |
| `chip` | 2 | local | — | solo INICIALIZACIÓN | Memoria que se está configurando (0 a 3). |
| `k` | 2 | local | — | solo INICIALIZACIÓN | Índice del comando que se envía (0 a 2). |
| `T_PWR`, `T_GAP`, `CMD`, `TX` | — | constantes | tabla de constantes | ESPERA, LIBERAR_CHIP, SERIAL (en las llamadas) | Tiempos, comandos y operación. |

### ACCESO (etapa 2)
 
**Diagrama:** `6_ACCESO`

<p align="center">
  <img src="../Images/ACCESO.svg" alt="ACCESO function">
</p>
 
**Finalidad.** Atiende las peticiones de la CPU una vez terminada la inicialización. Se repite indefinidamente y delega cada parte de la transacción en una subrutina:
 
1. Espera una petición válida (`cs` y `rd` o `wr`).
2. Captura la dirección, el dato y el tipo de operación, porque la CPU solo los señala durante un ciclo, y activa el `busy` correspondiente.
3. Calcula la memoria con DECODIFICACIÓN y la selecciona en el decodificador (`sel_o = sel`), siempre con CE# en alto.
4. Elige el opcode (`0x38` para escritura, `0xEB` para lectura), activa la memoria con `ACTIVAR_CHIP()` y envía el opcode.
5. Envía la dirección con DIRECCIONAMIENTO.
6. Llama a ESCRITURA, o a LECTURA y copia la palabra devuelta en `rdata`, la salida hacia la CPU.
7. Libera la memoria con `LIBERAR_CHIP(T_CPH)` y libera a la CPU con `wbusy = rbusy = 0`. En ese mismo ciclo la CPU toma `rdata`.
 
`wbusy` y `rbusy` deben subir en el mismo ciclo en que llega la petición, porque la CPU revisa esas señales en ese mismo ciclo. En la implementación son combinacionales.
 
**Activación física de la memoria.** El chip se activa dentro de `ACTIVAR_CHIP()` y no antes. La secuencia es:
 
1. `sel_o = sel` (caja de pin de ACCESO): cambian los pines A1 y A0 del SN74HCS138. Como G0# sigue en 1, las cuatro CE# siguen en alto y ninguna memoria se activa.
2. `ACTIVAR_CHIP()` → `ce_n_o = 0`: baja el pin G0#. El 138 baja su salida Yn (la elegida por A1 y A0), y con ella el CE# de esa memoria.
3. `ACTIVAR_CHIP()` → `ESPERA(T_DEC)`: cubre la propagación del 138 (hasta 53 ns). Al retornar, la memoria está activa.
4. Al final, `LIBERAR_CHIP(T_CPH)` sube G0#: el 138 sube el CE# y la memoria termina el comando.
 
**Transacción completa.** Así se reparte una lectura entre las funciones; la escritura es igual, salvo que no tiene ciclos de espera y en los datos es el controlador quien maneja el bus.
 
| Paso | Quién lo hace | Bus SIO | Ciclos de SCLK |
|---|---|---|---|
| Activar la memoria | ACCESO → `ACTIVAR_CHIP()` | — | — |
| Opcode `0xEB` | ACCESO → `SERIAL(TX, {OP, 24'b0}, 2)` | lo maneja el controlador | 2 |
| Dirección | DIRECCIONAMIENTO → `SERIAL(TX, {A, 8'b0}, 6)` | lo maneja el controlador | 6 |
| Espera (la memoria lee su arreglo interno) | LECTURA → `SERIAL(DUMMY, 32'b0, N_DUMMY)` | libre | 6 |
| Datos | LECTURA → `rx = SERIAL(RX, 32'b0, 8)` | **lo maneja la memoria** | 8 |
| Liberar la memoria | ACCESO → `LIBERAR_CHIP(T_CPH)` | — | — |
| Entregar la palabra (`rdata = palabra`, `rbusy = 0`) | ACCESO | — | — |
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `cs`, `rd`, `wr` | 1 + 1 + 1 | señal compartida (lee) | CPU | — | Petición de acceso, de lectura y de escritura. |
| `addr` | 25 | señal compartida (lee) | CPU | — | Dirección solicitada. |
| `wdata` | 32 | señal compartida (lee) | CPU | — | Dato que se va a escribir. |
| `rdata` | 32 | señal compartida (escribe) | — | CPU | Palabra leída. |
| `wbusy`, `rbusy` | 1 + 1 | señal compartida (escribe) | — | CPU | Escritura o lectura en curso. |
| `sel_o` | 2 | señal compartida (escribe) | — | SN74HCS138 A1 y A0 | Memoria seleccionada. |
| `addr_r` | 25 | local | — | DECODIFICACIÓN, DIRECCIONAMIENTO, ESCRITURA, LECTURA (como parámetro) | Dirección capturada. |
| `wdata_r` | 32 | local | — | ESCRITURA (como parámetro) | Dato capturado. |
| `we_r` | 1 | local | — | ESCRITURA, LECTURA (como parámetro) | Tipo de operación: 1 = escritura, 0 = lectura. |
| `OP` | 8 | local | — | SERIAL, ESCRITURA, LECTURA (como parámetro) | Opcode de la transacción. |
| `sel` | 2 | local | DECODIFICACIÓN (retorno) | `sel_o` | Memoria calculada. |
| `palabra` | 32 | local | LECTURA (retorno) | `rdata` | Palabra leída, en el orden de la CPU. |
| `OP_RD`, `OP_WR`, `T_CPH`, `TX` | — | constantes | tabla de constantes | — | Opcodes, tiempo de liberación y operación. |
 
ACCESO no escribe `ce_n_o` directamente: lo hace a través de `ACTIVAR_CHIP` y `LIBERAR_CHIP`.
 
## Subrutinas de ACCESO
 
### DECODIFICACIÓN
 
**Diagrama:** `7_DECODIFICACION`

<p align="center">
  <img src="../Images/DECODIFICACION.svg" alt="DECODIFICACIÓN function">
</p>
 
**Finalidad.** Determina **a cuál de las cuatro memorias** va la transacción. Toma los dos bits más altos de la dirección, que son los que van a las entradas A1 y A0 del SN74HCS138, y los devuelve. ACCESO los copia en `sel_o`, siempre con CE# en alto. DECODIFICACIÓN no toca los pines: la memoria se activa físicamente con la caja de pin `sel_o = sel` de ACCESO y la llamada `ACTIVAR_CHIP()` que la sigue.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `addr_r` | 25 | parámetro | ACCESO | — | Dirección capturada. |
| `sel` | 2 | retorno | — | ACCESO (`sel_o = sel`) | Memoria elegida: `sel[1]` → A1 (pin 2), `sel[0]` → A0 (pin 1). |
 
### DIRECCIONAMIENTO
 
**Diagrama:** `8_DIRECCIONAMIENTO`

<p align="center">
  <img src="../Images/DIRECCIONAMIENTO.svg" alt="DIRECCIONAMIENTO function">
</p>
 
**Finalidad.** Indica **en qué posición** dentro de la memoria elegida se lee o escribe, y la envía. Arma la dirección de 24 bits que espera la memoria:
 
- **Bit 23 en 0:** cada memoria solo usa `A[22:0]` (8 MB), pero el protocolo siempre envía 24 bits.
- **`addr_r[22:2]`:** la posición de la palabra dentro de la memoria.
- **Bits 1 y 0 en 0:** las transacciones siempre son de palabra completa y alineada.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `addr_r` | 25 | parámetro | ACCESO, PAUSA_CEM | — | Dirección capturada. |
| `A` | 24 | local | — | SERIAL (en la llamada) | Dirección dentro de la memoria. |
| `TX` | 2 | constante | tabla de constantes | SERIAL (en la llamada) | Operación de envío. |
 
| Llamada desde | Para qué |
|---|---|
| ACCESO | Enviar la dirección después del opcode. |
| PAUSA_CEM | Reenviar la dirección después del refresco. |
 
### ESCRITURA
 
**Diagrama:** `9_ESCRITURA`

<p align="center">
  <img src="../Images/ESCRITURA.svg" alt="ESCRITURA function">
</p>
 
**Finalidad.** Envía la palabra de la CPU a la memoria. Primero reordena los bytes para que salga primero el de la dirección más baja (`wdata_r[7:0]`). Antes de la fase de datos llama a PAUSA_CEM, por si hiciera falta el refresco.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `wdata_r` | 32 | parámetro | ACCESO | — | Dato capturado. |
| `OP`, `addr_r`, `we_r` | 8, 25, 1 | parámetros | ACCESO | PAUSA_CEM (en la llamada) | Datos de la transacción, por si hay que reenviar el encabezado. |
| `palabra_tx` | 32 | local | — | SERIAL (en la llamada) | `wdata_r` con los bytes reordenados. |
| `TX` | 2 | constante | tabla de constantes | SERIAL (en la llamada) | Operación de envío. |

### LECTURA
 
**Diagrama:** `10_LECTURA`

<p align="center">
  <img src="../Images/LECTURA.svg" alt="LECTURA function">
</p>
 
**Finalidad.** Recibe una palabra de la memoria y la devuelve en el orden que espera la CPU:
 
1. Genera los 6 ciclos de espera que exige el comando de lectura `0xEB`. Durante ellos el bus queda libre.
2. Llama a PAUSA_CEM, por si hiciera falta el refresco.
3. Recibe los 8 nibbles de datos: SERIAL devuelve la palabra recibida en `rx`.
4. Reordena los bytes y devuelve el resultado (`palabra`) a ACCESO, que lo entrega a la CPU en `rdata`.
 
El dato sale de la memoria **dentro** de la llamada `rx = SERIAL(RX, 32'b0, 8)`. Durante esos 8 ciclos el controlador libera el bus (`oe = 0000`); la memoria pone cada nibble en SIO[3:0] y SERIAL lo mete en `sr` (ver el ejemplo de SERIAL). La memoria responde porque, en la misma ventana de CE#, ya recibió el opcode `0xEB` y la dirección. Con el ejemplo de SERIAL, `rx = 0x1234_5678` y `palabra = 0x7856_3412`, así la CPU encuentra el byte de la dirección A (`0x12`) en `rdata[7:0]`.
 
| Variable | Ancho | Tipo | Viene de | Va hacia | Significado |
|---|---|---|---|---|---|
| `OP`, `addr_r`, `we_r` | 8, 25, 1 | parámetros | ACCESO | PAUSA_CEM (en la llamada) | Datos de la transacción, por si hay que reenviar el encabezado. |
| `palabra` | 32 | retorno | — | ACCESO (`rdata = palabra`) | Palabra en el orden de la CPU. |
| `rx` | 32 | local | SERIAL (retorno) | — | Palabra recibida, en el orden de llegada. En hardware es el mismo registro `sr` de SERIAL. |
| `RX`, `DUMMY`, `N_DUMMY` | — | constantes | tabla de constantes | SERIAL (en las llamadas) | Operaciones y ciclos de espera. |

### Resumen de llamadas

| Subrutina | Llamada desde | Para qué |
|---|---|---|
| DECODIFICACIÓN | ACCESO | Elegir la memoria antes de bajar CE#. |
| DIRECCIONAMIENTO | ACCESO, PAUSA_CEM | Enviar o reenviar la dirección. |
| ESCRITURA | ACCESO | Enviar los datos cuando `we_r = 1`. |
| LECTURA | ACCESO | Recibir los datos cuando `we_r = 0`. |
| PAUSA_CEM | ESCRITURA, LECTURA | Refrescar si se alcanzó `tCEM`. |
| SERIAL | INICIALIZACIÓN, ACCESO, DIRECCIONAMIENTO, ESCRITURA, LECTURA, PAUSA_CEM | Mover bits por el bus. |
| ACTIVAR_CHIP | INICIALIZACIÓN, ACCESO, PAUSA_CEM | Activar la memoria seleccionada (G0# en bajo + `T_DEC`). |
| LIBERAR_CHIP | INICIALIZACIÓN, ACCESO, PAUSA_CEM | Liberar la memoria (G0# en alto + tiempo mínimo). |
| ESPERA | INICIALIZACIÓN, ACTIVAR_CHIP, LIBERAR_CHIP | Cumplir tiempos mínimos. |

# **Paso a diagramas de estado**

Esta sección convierte cada diagrama funcional en una **máquina de estados (FSM)**. El diagrama funcional dice *qué* operaciones se hacen sobre los datos y en qué orden; el diagrama de estados separa ese comportamiento en dos partes:
 
- **Control:** la FSM, que decide en qué paso está el algoritmo y qué orden da en cada paso.
- **Datos (datapath):** los registros, contadores y comparadores que ejecutan esas órdenes y devuelven banderas de estado.
 
Es la misma separación del ejemplo `SEND_N_LEDS`: la operación `addr = 0` del funcional se convierte en la orden `rst` hacia el contador, `addr++` en la orden `inc`, y la comparación `addr == N_LEDS` en la bandera `z` que vuelve a la FSM.
 
## Cómo leer la trazabilidad
 
El diagrama `E0_GENERAL` muestra todo el controlador con una FSM por macroestado y las señales que las activan; los diagramas `E1` a `E10` muestran el interior de cada una. Cada FSM tiene dos tablas que la relacionan con su diagrama funcional:
 
- **Tabla de señales:** para cada señal nueva que aparece en el diagrama de estados, indica qué operación del diagrama funcional representa. Así se ve de dónde sale cada nombre que no existía en el funcional.
- **Tabla de estados:** para cada estado, indica de qué elementos del diagrama funcional proviene.
 
Los elementos del diagrama funcional se citan **por su texto**, tal como aparece en la imagen:
 
- **caja** `texto`: rectángulo con asignaciones. Las cajas de pin (paralelogramos) se citan igual, por el texto que va antes de la anotación entre paréntesis.
- **rombo** `texto`: decisión.
- **llamada** `texto`: caja de doble borde que llama a otro método o función.
- **inicio** / **fin**: óvalos de entrada y salida.
 
Cuando un mismo texto aparece más de una vez en un diagrama, se aclara cuál es por su posición o su contexto (por ejemplo, "tercer rombo `sclk_tick == 1 ?`").
 
**Procesos y subrutinas.** El diagrama funcional `0_PROCESOS` define tres procesos concurrentes: P1 (INICIALIZACIÓN → ACCESO con sus subrutinas), P2 (RELOJ) y P3 (VIGILANTE_CEM). Cada proceso concurrente se convierte en una FSM que corre siempre. Cada subrutina de P1 se convierte en una FSM que espera su pulso de inicio y responde con un pulso de fin (handshake, ver abajo). Las señales compartidas de `0_PROCESOS` (`en`, `sclk_tick`, `ce_n_o`, `t_cem`, etc.) son las líneas que conectan esas FSM.
 
## Reglas de conversión
 
| En el diagrama funcional | En el diagrama de estados |
|---|---|
| Caja con acción | Un estado. Sus asignaciones se vuelven **salidas** del estado (órdenes al datapath). |
| Rombo | Transiciones con condición. La comparación la hace un comparador del datapath, que entrega una bandera (`z_...`). |
| Rombo de espera con lazo "NO" | Un estado con **lazo sobre sí mismo** mientras no se cumpla la condición. |
| Caja inicial (declaración de variables internas) | **Valores de reset** de los registros. Si además es un punto al que el algoritmo vuelve, también es un estado. |
| Operación sobre datos (`x = 0`, `x ++`, `x = y`) | Orden al registro o contador: `x_clr`, `x_inc`, `x_ld`. |
| Operación que solo reordena o concatena bits (`swap`, `{1'b0, addr_r[22:2], 2'b00}`, `addr_r[24:23]`) | **No genera estado.** En hardware son cables (lógica combinacional). |
| Llamada a un método o función | Handshake: un estado que da el pulso `go` y un estado de espera que se queda en lazo hasta recibir `done` (ver abajo). |
 
Dos elementos consecutivos se pueden **unir en un solo estado** si el segundo no depende del resultado del primero, porque en hardware ambas órdenes se ejecutan en el mismo flanco de reloj. Si el segundo usa el valor que el primero acaba de cargar, deben ir en estados distintos. En cada FSM se indica qué elementos se unieron y por qué.
 
## Convenciones de los diagramas
 
- **Máquinas de Moore:** las salidas dependen solo del estado, como en el ejemplo. Dentro de cada círculo se listan **solo las salidas activas** (las que valen 1 o tienen un valor distinto de cero). Las salidas no listadas valen 0.
- **Los registros conservan su valor** mientras no reciban una orden. Por eso, por ejemplo, `ce_n_o` sigue en 0 en los estados de espera aunque no aparezca en el círculo.
- **Salidas marcadas con `*`** (solo en SERIAL): la orden se ejecuta únicamente en los ciclos en que `sclk_tick = 1`. Así cada medio periodo de SCLK dura `DIV_H` ciclos de `clk` sin agregar estados de espera.
- **Identificación.** Cada diagrama lleva arriba un recuadro con el nombre del diagrama y de la FSM, el proceso al que pertenece (P1, P2 o P3, como en `0_PROCESOS`), el diagrama funcional y la página de bloques que le corresponden, su estado de reset y la leyenda de trazos. Así el diagrama se puede identificar aunque se lea fuera de este documento.
- **Inicio por activación.** Las FSM llamadas (ESPERA, SERIAL, PAUSA_CEM, DIRECCIONAMIENTO, ESCRITURA y LECTURA) y ACCESO no empiezan por `reset` sino por su **señal de activación**, que viene de un estado de otra FSM. Esa señal se dibuja como un nodo amarillo de **ACTIVACIÓN** que nombra la señal y los estados que la emiten, con una flecha discontinua hacia el estado que la evalúa (el `_IDLE` de la FSM, o `A_INIT` en ACCESO). Del mismo modo, el nodo amarillo de **RETORNO** muestra hacia qué estados de espera (`_W`) vuelve el pulso de fin.
- **El reset no desaparece.** En hardware todas las FSM tienen un estado de reset: es el estado de reposo en el que esperan su activación. Ese estado se indica en el recuadro de identificación, pero no se dibuja como flecha de inicio, porque no es lo que pone a trabajar a la FSM.
- **Excepciones.** INICIALIZACIÓN no tiene un estado previo: su activación es el propio `reset` de la CPU (arranque del controlador). RELOJ y VIGILANTE_CEM son procesos concurrentes que corren desde el reset, así que conservan la flecha `reset`; sus señales de entrada y salida con otras FSM (`en`, `sclk_tick`, `ce_n_o`, `t_cem`) se muestran con nodos amarillos de ENTRADA y SALIDA.
- **Trazos.** Flecha continua: transición entre estados de la misma FSM. Flecha discontinua: señal entre FSM (activación, retorno o señal concurrente).
 
### Handshake entre FSM
 
Cada subrutina del funcional es una FSM independiente que espera un pulso `go` y responde con un pulso `done` de un ciclo. El pulso `go` es la forma física de la llamada y el pulso `done` la de su FIN (el retorno); por eso estas señales no aparecen en los diagramas funcionales. Una **llamada** del diagrama funcional se convierte, en quien llama, en dos estados:
 
1. **Estado de llamada:** `go_X = 1` durante un ciclo, junto con los parámetros de la llamada. En SERIAL, es el `start = 1 → start = 0` anotado en la caja de llamada del funcional.
2. **Estado de espera (`_W`):** `go_X = 0` y lazo sobre sí mismo mientras `done_X = 0`. Corresponde a la espera implícita de la llamada en el funcional: quien llama no continúa hasta que la subrutina llega a su FIN.
 
En el ejemplo `SEND_N_LEDS` esto aparece como tres estados (`START_SEND` con `init_led = 1`, `SEND_LED` con `init_led = 0` y `WAIT_TX` en espera). Aquí `SEND_LED` y `WAIT_TX` se unen en un solo estado de espera, porque ambos tienen la salida en 0 y no hacen nada más. El comportamiento es el mismo con un estado menos por llamada.
 
En la implementación, `DONE` es un **pulso de un ciclo**: solo vale 1 en el estado final del método llamado. Esto evita que quien llama lea un `DONE = 1` que quedó de la llamada anterior. Funciona porque quien llama ya está en su estado de espera cuando llega el pulso.
 
| Método llamado | Pulso de inicio | Pulso de fin | Parámetros | Lo llaman |
|---|---|---|---|---|
| ESPERA | `t_go` | `T_DONE` | `t_sel` | INICIALIZACIÓN, ACCESO, PAUSA_CEM (incluye las esperas de ACTIVAR_CHIP y LIBERAR_CHIP, expandidas en línea) |
| SERIAL | `start` | `DONE` | `dir`, `d_sel`, `ciclos` | INICIALIZACIÓN, ACCESO, DIRECCIONAMIENTO, ESCRITURA, LECTURA, PAUSA_CEM |
| DIRECCIONAMIENTO | `go_dir` | `done_dir` | — | ACCESO, PAUSA_CEM |
| ESCRITURA | `go_esc` | `done_esc` | — | ACCESO |
| LECTURA | `go_lec` | `done_lec` | — | ACCESO |
| PAUSA_CEM | `go_pau` | `done_pau` | — | ESCRITURA, LECTURA |
| ACCESO | `init_done` (de INICIALIZACIÓN) | — | — | arranca una sola vez al terminar INICIALIZACIÓN |
 
**Subrutinas expandidas en línea.** `ACTIVAR_CHIP()` y `LIBERAR_CHIP(T)` (funcionales `12_ACTIVAR_CHIP` y `13_LIBERAR_CHIP`) no tienen FSM propia: cada llamada se convierte en dos estados de la FSM que llama. El primero da la orden a `ce_n_o` (`ce_on` o `ce_off`) junto con la llamada a ESPERA, y el segundo espera `T_DONE`. Por eso, en las tablas de INICIALIZACIÓN, ACCESO y PAUSA_CEM esos estados citan la llamada y, entre paréntesis, la caja del diagrama de la subrutina de la que provienen.
 
**Recursos compartidos.** ESPERA, SERIAL y DIRECCIONAMIENTO tienen varios llamadores, pero las llamadas nunca se solapan: siempre hay una sola FSM activa en cada nivel. Por eso las señales `go` y los parámetros de todos los llamadores se combinan con una compuerta OR (cada FSM los pone en 0 fuera de su estado de llamada). Por la misma razón, cada señal `done` la espera una sola FSM a la vez.
 
### Codificaciones
 
Los parámetros de una llamada del funcional se traducen así:
 
| Señal | Valor | Argumento del funcional que representa |
|---|---|---|
| `t_sel` | `00` = PWR, `01` = DEC, `10` = GAP, `11` = CPH | El argumento de `ESPERA(T)`: `T_PWR`, `T_DEC`, `T_GAP` o `T_CPH`. |
| `dir` | `00` = TX, `01` = RX, `10` = DUMMY | El primer argumento de `SERIAL(dir, dato, ciclos)`. |
| `d_sel` | `000` = CERO, `001` = CMD, `010` = OP, `011` = A, `100` = PTX | El segundo argumento de `SERIAL`: `32'b0`, `{CMD[k], 24'b0}`, `{OP, 24'b0}`, `{A, 8'b0}` o `palabra_tx`. |
| `ciclos` | 2, 6, 8 o `N_DUMMY` | El tercer argumento de `SERIAL`. |
 
### Registros compartidos
 
- **`ce_n_o`:** un solo registro con dos órdenes: `ce_on` (representa `ce_n_o = 0`) y `ce_off` (representa `ce_n_o = 1`). Lo controlan INICIALIZACIÓN, ACCESO y PAUSA_CEM, a través de `ACTIVAR_CHIP` y `LIBERAR_CHIP` expandidas en línea en sus FSM. Su valor de reset es 1.
- **`sel_o`:** un solo registro con tres órdenes: `sel_ld_chip` (representa `sel_o = chip`), `sel_ld_dec` (representa `sel_o = sel`) y `sel_clr` (representa `sel_o = 00`).
- **`wbusy` y `rbusy`:** representan las asignaciones `wbusy = ...` y `rbusy = ...` de INICIALIZACIÓN y ACCESO. Se combinan así:
  - `wbusy = busy_i OR (busy_a AND we_r) OR (A_IDLE AND req AND wr)`
  - `rbusy = busy_i OR (busy_a AND NOT we_r) OR (A_IDLE AND req AND rd)`
 
  El último término es combinacional: sube `busy` en el mismo ciclo en que llega la petición, porque la CPU revisa esa señal en ese mismo ciclo.

## E0_GENERAL · diagrama de estados general
 
**Diagrama:** `E0_GENERAL` · **Equivale a:** `0_PROCESOS` (funcionales) y `B0 SPIRAM_CTRL` (bloques)

<p align="center">
  <img src="../Images/GENERAL_S.svg" alt="GENERAL_S diagram">
</p>

`E0_GENERAL` reduce todo el controlador a un solo nivel: **cada FSM es un macroestado** y su detalle interno está en el diagrama `E` que indica su recuadro. Las flechas discontinuas son las señales que activan cada FSM y las que la hacen retornar. Cumple para los diagramas de estados el mismo papel que `0_PROCESOS` para los funcionales: desde aquí se ve qué FSM existen, quién activa a quién y con qué señal, y luego se baja al diagrama de cada una.
 
Cómo leerlo:
 
- **Recuadro redondeado:** una FSM. Indica su diagrama, el estado por el que **entra** (el que evalúa la señal de activación), el estado por el que **sale** (el que emite el pulso de fin) y la lista de sus estados. `X(_W)` abrevia un estado de llamada `X` seguido de su estado de espera `X_W`.
- **Flecha discontinua de llamada:** va de quien llama a la FSM llamada. Su etiqueta dice `activación / retorno` y, en la segunda línea, los estados de quien llama que dan la activación. El retorno llega al estado `_W` que sigue a cada uno de ellos.
- **Recuadros grises:** elementos del datapath que comunican FSM sin ser FSM: el registro `ce_n_o` (lo escriben INICIALIZACIÓN, ACCESO y PAUSA_CEM y lo lee VIGILANTE_CEM) y DECODIFICACIÓN (combinacional, la usa `A_SEL`).
- **Flecha continua:** `reset` de la CPU, que activa INICIALIZACIÓN. RELOJ y VIGILANTE_CEM también arrancan con el reset; se indica dentro de su recuadro para no cruzar todo el diagrama.
 
| FSM (macroestado) | Diagrama | Se activa con | Desde (estados) | Entra en | Sale por | Retorna a |
|---|---|---|---|---|---|---|
| INICIALIZACIÓN | `E6` | `reset` | CPU | `I_RESET` | `I_DONE` (`init_done`) | — (activa ACCESO) |
| ACCESO | `E7` | `init_done` | `I_DONE` | `A_INIT` | — (bucle permanente) | — |
| ESCRITURA | `E9` | `go_esc` | `A_ESC` | `W_IDLE` | `W_FIN` (`done_esc`) | `A_ESC_W` |
| LECTURA | `E10` | `go_lec` | `A_LEC` | `L_IDLE` | `L_FIN` (`done_lec`) | `A_LEC_W` |
| PAUSA_CEM | `E5` | `go_pau` | `W_PAU`, `L_PAU` | `P_IDLE` | `P_FIN` (`done_pau`) | `W_PAU_W`, `L_PAU_W` |
| DIRECCIONAMIENTO | `E8` | `go_dir` | `A_DIR`, `P_DIR` | `D_IDLE` | `D_FIN` (`done_dir`) | `A_DIR_W`, `P_DIR_W` |
| SERIAL | `E4` | `start` | `I_TX`, `A_OP`, `P_OP`, `P_DUM`, `D_TX`, `W_TX`, `L_DUM`, `L_RX` | `S_IDLE` | `S_END` (`DONE`) | el `_W` de cada uno |
| ESPERA | `E2` | `t_go` | `I_PWR`, `I_CE`, `I_CEOFF`, `A_CE`, `A_CLOSE`, `P_CEOFF`, `P_CEON` | `E_IDLE` | `E_FIN` (`T_DONE`) | `I_PWR_W`, `I_CE_W`, `I_GAP_W`, `A_CE_W`, `A_CPH_W`, `P_CPH_W`, `P_DEC_W` |
| RELOJ | `E1` | `reset` (concurrente); trabaja mientras `en = 1` | `S_LD_TX`, `S_LD_RX`, `S_LO`, `S_HI`, `S_FIN` | `R_STOP` | `R_RUN` (`sclk_tick`) | lo leen `S_LO`, `S_HI`, `S_FIN` |
| VIGILANTE_CEM | `E3` | `reset` (concurrente); cuenta mientras `ce_n_o = 0` | `ce_on`: `I_CE`, `A_CE`, `P_CEON` | `V_REPOSO` | `V_LIMITE` (`t_cem`) | lo lee `P_IDLE` |
 
**Recorrido de una transacción en `E0_GENERAL`:**
 
1. `reset` activa INICIALIZACIÓN. Para cada memoria y cada comando usa ESPERA (`t_go`) y SERIAL (`start`). SERIAL, a su vez, enciende RELOJ con `en` y avanza con `sclk_tick`. Al terminar, `I_END` deja `qpi = 1` y `sel_o = 00`, y `I_DONE` mantiene `init_done = 1`.
2. `init_done` activa ACCESO, que queda en `A_IDLE` esperando a la CPU.
3. Con una petición: `A_SEL` usa DECODIFICACIÓN, `A_CE` activa ESPERA (CE# en bajo), `A_OP` activa SERIAL (opcode) y `A_DIR` activa DIRECCIONAMIENTO, que activa SERIAL (dirección).
4. `A_ESC` activa ESCRITURA o `A_LEC` activa LECTURA. Ambas activan PAUSA_CEM antes de la fase de datos; PAUSA_CEM consulta `t_cem` de VIGILANTE_CEM y, si hace falta, usa ESPERA, SERIAL y DIRECCIONAMIENTO para refrescar y reanudar. Después, ESCRITURA o LECTURA activan SERIAL para los datos.
5. `A_CLOSE` activa ESPERA (CE# en alto) y ACCESO vuelve a `A_IDLE`.

## Métodos
 
### RELOJ
 
**Diagrama de estados:** `E1_RELOJ` · **Diagrama funcional:** `1_RELOJ`

<p align="center">
  <img src="../Images/RELOJ_S.svg" alt="RELOJ_S method">
</p>
 
**Inicio:** `reset` (proceso concurrente P2) · **Entrada:** `en` ← SERIAL (`S_LD_TX`, `S_LD_RX`, `S_LO`, `S_HI`, `S_FIN`) · **Salida:** `sclk_tick` → SERIAL (`S_LO`, `S_HI`, `S_FIN`)
 
RELOJ es el proceso concurrente P2 (ver `0_PROCESOS`). La caja `esperar siguiente ciclo de clk` del funcional no genera estado: es el propio registro de estado de la FSM, que avanza una vez por ciclo.
 
Las cajas `div_cnt = 0 ; sclk_tick = 1` y `div_cnt ++ ; sclk_tick = 0` del funcional se resuelven con un **contador módulo `DIV_H`**: cuenta y vuelve a 0 solo al llegar a `DIV_H − 1`. Por eso basta con dos estados, detenido y contando. `sclk_tick` no es una salida de estado sino la salida del comparador del contador, habilitada por el estado: `sclk_tick = tick_en AND tc`, donde `tc = (div_cnt == DIV_H − 1)`. Con `DIV_H = 1`, `tc` vale siempre 1 y hay un pulso en cada ciclo de `R_RUN`.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `en` | entrada | SERIAL | Activa la generación de pulsos. | rombo `en == 1 ?` |
| `div_clr` | salida | contador `div_cnt` | Pone el contador en 0. | `div_cnt = 0` (caja `valores de reset: ...` y caja de la rama NO de `en == 1 ?`) |
| `div_en` | salida | contador `div_cnt` | Cuenta módulo `DIV_H`. | caja `div_cnt ++ ; sclk_tick = 0` y `div_cnt = 0` de la caja `div_cnt = 0 ; sclk_tick = 1` |
| `tc` | bandera del datapath | comparador | La cuenta llegó al final. | rombo `div_cnt == DIV_H - 1 ?` |
| `tick_en` | salida | compuerta de `sclk_tick` | Deja pasar el pulso del comparador. | `sclk_tick = 1` y `sclk_tick = 0` según la rama del rombo `div_cnt == DIV_H - 1 ?` |
| `sclk_tick` | salida del datapath | SERIAL | `tick_en AND tc`. | `sclk_tick` |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `1_RELOJ`) |
|---|---|---|---|
| `R_STOP` | `div_clr` | `en = 1` → `R_RUN` | caja `valores de reset: div_cnt = 0 ; sclk_tick = 0` y caja `div_cnt = 0 ; sclk_tick = 0` de la rama NO de `en == 1 ?` |
| `R_RUN` | `div_en`, `tick_en` | `en = 0` → `R_STOP` | rombo `div_cnt == DIV_H - 1 ?`, caja `div_cnt = 0 ; sclk_tick = 1` y caja `div_cnt ++ ; sclk_tick = 0` |

### ESPERA
 
**Diagrama de estados:** `E2_ESPERA` · **Diagrama funcional:** `2_ESPERA`

<p align="center">
  <img src="../Images/ESPERA_S.svg" alt="ESPERA_S method">
</p>
 
**Activación:** `t_go` (con `t_sel`) desde `I_PWR`, `I_CE`, `I_CEOFF`, `A_CE`, `A_CLOSE`, `P_CEOFF`, `P_CEON` · **Retorno:** `T_DONE` hacia `I_PWR_W`, `I_CE_W`, `I_GAP_W`, `A_CE_W`, `A_CPH_W`, `P_CPH_W`, `P_DEC_W` · **Estado de reset:** `E_IDLE`
 
En `E_IDLE` carga en cada ciclo la constante elegida por `t_sel`. En el ciclo en que llega `t_go`, el valor cargado es el del llamador. La espera real es `T` ciclos más 2 del handshake; como todas las constantes son tiempos **mínimos** del datasheet, esos 2 ciclos extra no afectan.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `t_go` | entrada | INICIALIZACIÓN, ACCESO, PAUSA_CEM | Pulso de inicio. | entrada a `ESPERA(T)` (la llamada en quien llama) |
| `t_sel` | entrada | los mismos | Elige la constante. | el argumento `T` de `ESPERA(T)` |
| `z_t` | entrada (bandera) | comparador `cnt_t == T − 1` | La cuenta llegó al final. | rombo `cnt_t == T - 1 ?` |
| `t_clr` | salida | contador `cnt_t` | Pone el contador en 0. | caja `cnt_t = 0` |
| `tlim_ld` | salida | registro del límite `T` | Guarda la constante elegida. | recepción del parámetro `T` |
| `t_inc` | salida | contador `cnt_t` | Incrementa el contador. | caja `cnt_t ++` |
| `T_DONE` | salida | quien llamó | Pulso de fin. | fin `FIN: retorna` |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `2_ESPERA`) |
|---|---|---|---|
| `E_IDLE` | `t_clr`, `tlim_ld` | `t_go = 1` → `E_CNT` | inicio `ESPERA(T)` y caja `cnt_t = 0` |
| `E_CNT` | `t_inc` | `z_t = 1` → `E_FIN` | rombo `cnt_t == T - 1 ?` y caja `cnt_t ++` |
| `E_FIN` | `T_DONE` | → `E_IDLE` | fin `FIN: retorna` |

### VIGILANTE_CEM
 
**Diagrama de estados:** `E3_VIGILANTE_CEM` · **Diagrama funcional:** `3_VIGILANTE_CEM`

<p align="center">
  <img src="../Images/VIGILANTE_CEM_S.svg" alt="VIGILANTE_CEM_S method">
</p>
 
**Inicio:** `reset` (proceso concurrente P3) · **Entrada:** `ce_n_o` ← registro `ce_n_o` · **Salida:** `t_cem` → PAUSA_CEM (`P_IDLE`)
 
VIGILANTE_CEM es el proceso concurrente P3 (ver `0_PROCESOS`). La caja `esperar siguiente ciclo de clk` del funcional no genera estado: es el propio registro de estado de la FSM, que avanza una vez por ciclo.
 
Cuando `ce_n_o` sube, vuelve a reposo desde cualquier estado: esa condición tiene prioridad, igual que en el funcional, donde el rombo `ce_n_o == 1 ?` se evalúa antes que el límite. En `V_LIMITE` el contador se detiene y `t_cem` se mantiene en 1 hasta que `ce_n_o` suba.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `ce_n_o` | entrada | registro `ce_n_o` | Estado del CE#. | rombo `ce_n_o == 1 ?` |
| `z_cem` | entrada (bandera) | comparador `cem_cnt == T_CEM_LIM` | Se alcanzó el límite. | rombo `cem_cnt == T_CEM_LIM ?` |
| `cem_clr` | salida | contador `cem_cnt` | Pone el contador en 0. | `cem_cnt = 0` (caja `valores de reset: ...` y caja de la rama SI de `ce_n_o == 1 ?`) |
| `cem_inc` | salida | contador `cem_cnt` | Incrementa el contador. | caja `cem_cnt ++ ; t_cem = 0` |
| `t_cem` | salida | PAUSA_CEM | Aviso de límite alcanzado. | caja `t_cem = 1` |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `3_VIGILANTE_CEM`) |
|---|---|---|---|
| `V_REPOSO` | `cem_clr` | `ce_n_o = 0` → `V_CUENTA` | caja `valores de reset: cem_cnt = 0 ; t_cem = 0` y caja `cem_cnt = 0 ; t_cem = 0` de la rama SI de `ce_n_o == 1 ?` |
| `V_CUENTA` | `cem_inc` | `ce_n_o = 1` → `V_REPOSO`; `z_cem = 1` → `V_LIMITE` | caja `cem_cnt ++ ; t_cem = 0` |
| `V_LIMITE` | `t_cem` | `ce_n_o = 1` → `V_REPOSO` | caja `t_cem = 1` |
 
### SERIAL
 
**Diagrama de estados:** `E4_SERIAL` · **Diagrama funcional:** `4_SERIAL`

<p align="center">
  <img src="../Images/SERIAL_S.svg" alt="SERIAL_S method">
</p>
 
**Activación:** `start` (con `dir`, `d_sel`, `ciclos`) desde `I_TX`, `A_OP`, `P_OP`, `P_DUM`, `D_TX`, `W_TX`, `L_DUM`, `L_RX` · **Retorno:** `DONE` hacia el estado `_W` de cada uno · **Estado de reset:** `S_IDLE`
 
**Qué cambia respecto al funcional:**
 
- En el funcional, SERIAL es una subrutina: empieza con la llamada `SERIAL(dir, dato, ciclos)` y termina con `FIN: devuelve sr`. En hardware, la llamada es el pulso `start` y el retorno es el pulso `DONE`. Entre llamadas, la FSM espera en `S_IDLE`.
- Los valores de reset de `sclk_o`, `sio_out` y `oe` están declarados en `0_PROCESOS` (señales compartidas): `sclk_o = 0`, `sio_out = 0000`, `oe = 1111`.
- La caja `cnt = 0 ; en = 1` se une con la caja `sr = dato ; oe = ...` (o con `oe = 0000`): ninguna depende de la otra.
- Cada rombo `sclk_tick == 1 ?` se une con la caja que lo sigue: el estado da la orden, y esta solo se ejecuta cuando llega el pulso (salidas con `*`).
- `sio_out` es un **registro**, no un cable desde `sr`. Se carga en el medio periodo bajo (`S_LO`) y no cambia cuando `sr` se desplaza en el flanco de subida (`S_HI`). Así el dato se mantiene estable después del flanco, como exige `tHD` del datasheet.
- `qpi` no afecta las transiciones: solo elige, en el datapath, si el desplazamiento es de 1 o 4 bits y qué valor toma `oe` con `oe_tx`.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `start` | entrada | llamadores | Pulso de inicio. | la llamada `SERIAL(dir, dato, ciclos)` (inicio del diagrama) |
| `dir` | entrada | llamadores | Operación (`TX`, `RX`, `DUMMY`). | parámetro `dir` y rombo `dir == TX ?` |
| `sclk_tick` | entrada | RELOJ (P2) | Autoriza el siguiente medio periodo. | los tres rombos `sclk_tick == 1 ?` |
| `z_last` | entrada (bandera) | comparador `cnt == ciclos − 1` | Es el último ciclo de SCLK. | rombo `cnt == ciclos ?` |
| `ciclos_ld` | salida | registro `ciclos` | Guarda la duración pedida. | recepción del parámetro `ciclos` |
| `cnt_clr` | salida | contador `cnt` | Pone el contador en 0. | `cnt = 0` de la caja `cnt = 0 ; en = 1` |
| `sr_ld` | salida | registro `sr` | Carga el dato elegido por `d_sel`. | `sr = dato` |
| `oe_tx` | salida | registro `oe` | `oe = 1111` (QPI) o `0001` (SPI). | `oe = qpi ? 1111 : 0001` |
| `oe_off` | salida | registro `oe` | `oe = 0000`, bus libre. | caja `oe = 0000` y `oe = 0000` de la caja `oe = 0000 ; en = 0` |
| `en` | salida | RELOJ (P2) | Activa o detiene la generación de `sclk_tick`. | `en = 1` (caja `cnt = 0 ; en = 1`) y `en = 0` (caja `oe = 0000 ; en = 0`) |
| `sclk_lo*` | salida | registro `sclk_o` | Pone SCLK en 0. | `sclk_o = 0` (caja después del primer rombo `sclk_tick == 1 ?` y caja `sclk_o = 0` del final) |
| `sio_ld*` | salida | registro `sio_out` | Copia la parte alta de `sr` al bus. | `sio_out = sr[31:28]` / `sio_out[0] = sr[31]` |
| `sclk_hi*` | salida | registro `sclk_o` | Pone SCLK en 1. | `sclk_o = 1` |
| `sr_sh*` | salida | registro `sr` | Desplaza y mete `sio_in` por la derecha. | `sr = {sr[27:0], sio_in[3:0]}` / `sr = {sr[30:0], sio_in[1]}` |
| `cnt_inc*` | salida | contador `cnt` | Cuenta un ciclo de SCLK. | `cnt ++` |
| `DONE` | salida | llamadores | Pulso de fin. | fin `FIN: devuelve sr` (el valor devuelto es el contenido del registro `sr`) |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `4_SERIAL`) |
|---|---|---|---|
| `S_IDLE` | `ciclos_ld` | `start = 1` y `dir = TX` → `S_LD_TX`; `start = 1` y `dir ≠ TX` → `S_LD_RX` | inicio `SERIAL(dir, dato, ciclos)` y rombo `dir == TX ?` |
| `S_LD_TX` | `cnt_clr`, `sr_ld`, `oe_tx`, `en` | → `S_LO` | caja `cnt = 0 ; en = 1` + caja `sr = dato ; oe = qpi ? 1111 : 0001` |
| `S_LD_RX` | `cnt_clr`, `oe_off`, `en` | → `S_LO` | caja `cnt = 0 ; en = 1` + caja `oe = 0000` |
| `S_LO` | `en`, `sclk_lo*`, `sio_ld*` | `sclk_tick = 1` → `S_HI` | primer rombo `sclk_tick == 1 ?` + caja `sclk_o = 0 ; qpi = 1: sio_out = sr[31:28] ...` |
| `S_HI` | `en`, `sclk_hi*`, `sr_sh*`, `cnt_inc*` | `sclk_tick = 1` y `z_last = 0` → `S_LO`; `sclk_tick = 1` y `z_last = 1` → `S_FIN` | segundo rombo `sclk_tick == 1 ?` + caja `sclk_o = 1 ; qpi = 1: sr = {...} ; cnt ++` + rombo `cnt == ciclos ?` |
| `S_FIN` | `en`, `sclk_lo*` | `sclk_tick = 1` → `S_END` | tercer rombo `sclk_tick == 1 ?` + caja `sclk_o = 0` del final |
| `S_END` | `oe_off`, `DONE` | → `S_IDLE` | caja `oe = 0000 ; en = 0` y fin `FIN: devuelve sr` |
 
### PAUSA_CEM
 
**Diagrama de estados:** `E5_PAUSA_CEM` · **Diagrama funcional:** `11_PAUSA_CEM`

<p align="center">
  <img src="../Images/PAUSA_CEM_S.svg" alt="PAUSA_CEM_S method">
</p>
 
**Activación:** `go_pau` desde `W_PAU`, `L_PAU` · **Retorno:** `done_pau` hacia `W_PAU_W`, `L_PAU_W` · **Estado de reset:** `P_IDLE`
 
El rombo `t_cem == 1 ?` se evalúa en la misma transición que recibe `go_pau`. Si no hace falta pausar, pasa directo a `P_FIN` y devuelve el control en 2 ciclos. Cada caja que cambia CE# se une con la llamada a ESPERA que la sigue, porque la espera empieza a contar desde el mismo flanco en que cambia CE#.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `go_pau` | entrada | ESCRITURA, LECTURA | Pulso de inicio. | inicio `PAUSA_CEM(...)` |
| `t_cem` | entrada | VIGILANTE_CEM | Aviso de límite. | rombo `t_cem == 1 ?` |
| `we_r` | entrada | registro de ACCESO | 1 = escritura, 0 = lectura. | rombo `we_r == 0 ?` |
| `T_DONE` | entrada | ESPERA | Fin de la espera. | fin de las esperas de `LIBERAR_CHIP(T_CPH)` y `ACTIVAR_CHIP()` |
| `DONE` | entrada | SERIAL | Fin del envío. | retorno de las llamadas `SERIAL(TX, {OP, 24'b0}, 2)` y `SERIAL(DUMMY, 32'b0, N_DUMMY)` |
| `done_dir` | entrada | DIRECCIONAMIENTO | Fin del envío de la dirección. | retorno de la llamada `DIRECCIONAMIENTO(addr_r)` |
| `ce_off` | salida | registro `ce_n_o` | Sube CE#. | llamada `LIBERAR_CHIP(T_CPH)` (caja `ce_n_o = 1`) |
| `ce_on` | salida | registro `ce_n_o` | Baja CE#. | llamada `ACTIVAR_CHIP()` (caja `ce_n_o = 0`) |
| `t_go`, `t_sel` | salidas | ESPERA | Llamada a ESPERA. | `ESPERA(T_CPH)` de `LIBERAR_CHIP` y `ESPERA(T_DEC)` de `ACTIVAR_CHIP` |
| `start`, `dir`, `d_sel`, `ciclos` | salidas | SERIAL | Llamada a SERIAL. | llamadas `SERIAL(TX, {OP, 24'b0}, 2)` y `SERIAL(DUMMY, 32'b0, N_DUMMY)` |
| `go_dir` | salida | DIRECCIONAMIENTO | Llamada a DIRECCIONAMIENTO. | llamada `DIRECCIONAMIENTO(addr_r)` |
| `done_pau` | salida | ESCRITURA, LECTURA | Pulso de fin. | fin `FIN: retorna (continúa donde iba)` |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `11_PAUSA_CEM`) |
|---|---|---|---|
| `P_IDLE` | — | `go_pau = 1` y `t_cem = 0` → `P_FIN`; `go_pau = 1` y `t_cem = 1` → `P_CEOFF` | inicio, caja `(sin variables internas)` y rombo `t_cem == 1 ?` |
| `P_CEOFF` | `ce_off`, `t_go`, `t_sel = CPH` | → `P_CPH_W` | llamada `LIBERAR_CHIP(T_CPH)` (caja `ce_n_o = 1` + llamada `ESPERA(T)`) |
| `P_CPH_W` | — | `T_DONE = 1` → `P_CEON` | llamada `LIBERAR_CHIP(T_CPH)` (espera de `ESPERA(T)`) |
| `P_CEON` | `ce_on`, `t_go`, `t_sel = DEC` | → `P_DEC_W` | llamada `ACTIVAR_CHIP()` (caja `ce_n_o = 0` + llamada `ESPERA(T_DEC)`) |
| `P_DEC_W` | — | `T_DONE = 1` → `P_OP` | llamada `ACTIVAR_CHIP()` (espera de `ESPERA(T_DEC)`) |
| `P_OP` | `start`, `dir = TX`, `d_sel = OP`, `ciclos = 2` | → `P_OP_W` | llamada `SERIAL(TX, {OP, 24'b0}, 2)` |
| `P_OP_W` | — | `DONE = 1` → `P_DIR` | espera del retorno de `SERIAL(TX, {OP, 24'b0}, 2)` |
| `P_DIR` | `go_dir` | → `P_DIR_W` | llamada `DIRECCIONAMIENTO(addr_r)` |
| `P_DIR_W` | — | `done_dir = 1` y `we_r = 1` → `P_FIN`; `done_dir = 1` y `we_r = 0` → `P_DUM` | espera de `DIRECCIONAMIENTO` + rombo `we_r == 0 ?` |
| `P_DUM` | `start`, `dir = DUMMY`, `d_sel = CERO`, `ciclos = N_DUMMY` | → `P_DUM_W` | llamada `SERIAL(DUMMY, 32'b0, N_DUMMY)` |
| `P_DUM_W` | — | `DONE = 1` → `P_FIN` | espera del retorno de `SERIAL(DUMMY, 32'b0, N_DUMMY)` |
| `P_FIN` | `done_pau` | → `P_IDLE` | fin `FIN: retorna (continúa donde iba)` |
 
## Funciones
 
### INICIALIZACIÓN
 
**Diagrama de estados:** `E6_INICIALIZACION` · **Diagrama funcional:** `5_INICIALIZACION`

<p align="center">
  <img src="../Images/INICIALIZACIÓN_S.svg" alt="INICIALIZACIÓN_S function">
</p>
 
**Activación:** `reset` de la CPU (no hay estado previo) · **Fin de etapa:** `init_done` desde `I_DONE` hacia ACCESO (`A_INIT`) · **Estado de reset:** `I_RESET`
 
**Qué cambia respecto al funcional:**
 
- La caja inicial son los valores de reset, y el rombo `¿reset liberado?` es el propio estado de reset: mientras `reset` está activo, la FSM permanece en `I_RESET`.
- La caja `sel_o = chip` y la caja `ce_n_o = 0` de `ACTIVAR_CHIP()` van en **estados separados a propósito**: si cambiaran en el mismo flanco, el 138 podría generar un pulso espurio en el CE# de otra memoria.
- `ACTIVAR_CHIP()` y `LIBERAR_CHIP(T_GAP)` se expanden en línea: cada una ocupa dos estados (la orden a `ce_n_o` junto con la llamada a ESPERA, y la espera de `T_DONE`).
- Los rombos `k == 2 ?` y `chip == 3 ?` se evalúan juntos al salir de `I_GAP_W`. Las banderas `z_k` y `z_chip` comparan el valor actual, antes de incrementar.
- La caja final del funcional se reparte en dos estados:
  - **`I_END`** dura un ciclo: pone `qpi = 1` y `sel_o = 00` y libera a la CPU (`busy_i = 0`).
  - **`I_DONE`** es el estado final permanente: mantiene `init_done = 1` para que ACCESO empiece. Su lazo es **incondicional** («siempre»): no evalúa ninguna condición y solo sale con el próximo `reset`, que lleva la FSM a `I_RESET`.
- Se separan porque las salidas son de Moore: un estado permanente repite sus órdenes en cada ciclo. Si `I_END` fuera el estado final, `sel_clr` seguiría activo mientras ACCESO trabaja y chocaría con `sel_ld_dec` de `A_SEL` en el mismo registro `sel_o` (todas las transacciones irían a la memoria 0). Regla: **un estado que se queda para siempre no debe dar órdenes a registros que otra FSM también controla.**
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `reset` | entrada | caja negra | Mantiene la FSM en `I_RESET`. | rombo `¿reset liberado?` |
| `T_DONE` | entrada | ESPERA | Fin de la espera. | fin de las llamadas `ESPERA(...)` |
| `DONE` | entrada | SERIAL | Fin del envío. | retorno de la llamada `SERIAL(TX, {CMD[k], 24'b0}, 8)` |
| `z_k` | entrada (bandera) | comparador `k == 2` | Último comando del chip. | rombo `k == 2 ?` |
| `z_chip` | entrada (bandera) | comparador `chip == 3` | Último chip. | rombo `chip == 3 ?` |
| `busy_i` | salida | `wbusy`, `rbusy` | Mantiene a la CPU en espera. | `wbusy = 1 ; rbusy = 1` de la caja inicial y `wbusy = 0 ; rbusy = 0` de la caja final |
| `ce_on` | salida | registro `ce_n_o` | Baja CE#. | llamada `ACTIVAR_CHIP()` (caja `ce_n_o = 0`) |
| `ce_off` | salida | registro `ce_n_o` | Sube CE#. | `ce_n_o = 1` de la caja inicial y llamada `LIBERAR_CHIP(T_GAP)` (caja `ce_n_o = 1`) |
| `sel_ld_chip` | salida | registro `sel_o` | Selecciona el chip actual. | caja `sel_o = chip` |
| `sel_clr` | salida | registro `sel_o` | Vuelve a `00`. | `sel_o = 00` (caja inicial y caja final) |
| `chip_clr` | salida | contador `chip` | Reinicia el chip. | `chip = 0` de la caja inicial |
| `chip_inc` | salida | contador `chip` | Avanza al siguiente chip. | `chip ++` de la caja `chip ++ ; k = 0` |
| `k_clr` | salida | contador `k` | Reinicia el comando. | `k = 0` (caja inicial y caja `chip ++ ; k = 0`) |
| `k_inc` | salida | contador `k` | Avanza al siguiente comando. | caja `k ++` |
| `qpi_set` | salida | registro `qpi` | Pasa el bus a modo QPI. | `qpi = 1` de la caja final |
| `t_go`, `t_sel` | salidas | ESPERA | Llamada a ESPERA. | llamada `ESPERA(T_PWR)`, `ESPERA(T_DEC)` de `ACTIVAR_CHIP` y `ESPERA(T_GAP)` de `LIBERAR_CHIP` |
| `start`, `dir`, `d_sel`, `ciclos` | salidas | SERIAL | Llamada a SERIAL. | llamada `SERIAL(TX, {CMD[k], 24'b0}, 8)` |
| `init_done` | salida | ACCESO | La inicialización terminó (nivel, se mantiene en `I_DONE`). | fin `FIN → ACCESO` |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `5_INICIALIZACION`) |
|---|---|---|---|
| `I_RESET` | `busy_i`, `ce_off`, `sel_clr`, `chip_clr`, `k_clr` | `reset` liberado → `I_PWR` | inicio, caja inicial `wbusy = 1 ; rbusy = 1 ; ...` y rombo `¿reset liberado?` |
| `I_PWR` | `busy_i`, `t_go`, `t_sel = PWR` | → `I_PWR_W` | llamada `ESPERA(T_PWR)` |
| `I_PWR_W` | `busy_i` | `T_DONE = 1` → `I_SEL` | espera de la llamada `ESPERA(T_PWR)` |
| `I_SEL` | `busy_i`, `sel_ld_chip` | → `I_CE` | caja `sel_o = chip` |
| `I_CE` | `busy_i`, `ce_on`, `t_go`, `t_sel = DEC` | → `I_CE_W` | llamada `ACTIVAR_CHIP()` (caja `ce_n_o = 0` + llamada `ESPERA(T_DEC)`) |
| `I_CE_W` | `busy_i` | `T_DONE = 1` → `I_TX` | llamada `ACTIVAR_CHIP()` (espera de `ESPERA(T_DEC)`) |
| `I_TX` | `busy_i`, `start`, `dir = TX`, `d_sel = CMD`, `ciclos = 8` | → `I_TX_W` | llamada `SERIAL(TX, {CMD[k], 24'b0}, 8)` |
| `I_TX_W` | `busy_i` | `DONE = 1` → `I_CEOFF` | espera del retorno de `SERIAL(TX, {CMD[k], 24'b0}, 8)` |
| `I_CEOFF` | `busy_i`, `ce_off`, `t_go`, `t_sel = GAP` | → `I_GAP_W` | llamada `LIBERAR_CHIP(T_GAP)` (caja `ce_n_o = 1` + llamada `ESPERA(T)`) |
| `I_GAP_W` | `busy_i` | `T_DONE = 1` y `z_k = 0` → `I_KINC`; `T_DONE = 1`, `z_k = 1` y `z_chip = 0` → `I_CHIP`; `T_DONE = 1`, `z_k = 1` y `z_chip = 1` → `I_END` | llamada `LIBERAR_CHIP(T_GAP)` (espera de `ESPERA(T)`) + rombo `k == 2 ?` + rombo `chip == 3 ?` |
| `I_KINC` | `busy_i`, `k_inc` | → `I_CE` | caja `k ++` |
| `I_CHIP` | `busy_i`, `chip_inc`, `k_clr` | → `I_SEL` | caja `chip ++ ; k = 0` |
| `I_END` | `qpi_set`, `sel_clr` | → `I_DONE` | caja `qpi = 1 ; sel_o = 00 ; wbusy = 0 ; rbusy = 0` |
| `I_DONE` | `init_done` | siempre → `I_DONE` (sale solo con `reset`) | fin `FIN → ACCESO` |
 
### ACCESO
 
**Diagrama de estados:** `E7_ACCESO` · **Diagrama funcional:** `6_ACCESO`

<p align="center">
  <img src="../Images/ACCESO_S.svg" alt="ACCESO_S function">
</p>
 
**Activación:** `init_done` desde `I_DONE` · **Retorno:** ninguno (bucle permanente) · **Estado de reset:** `A_INIT`
 
**Qué cambia respecto al funcional:**
 
- **La caja de captura (`addr_r = addr ; wdata_r = wdata ; we_r = wr ; ...`) se ejecuta en `A_IDLE`.** Los pulsos `rd` y `wr` de la CPU duran un solo ciclo: si la captura se hiciera en el estado siguiente, el pulso ya no estaría. Por eso `A_IDLE` da la orden `cap_ld` en todos sus ciclos; en el ciclo en que llega la petición, captura los valores correctos y sale.
- **La llamada `sel = DECODIFICACIÓN(addr_r)` no genera estado:** `sel = addr_r[24:23]` es un par de cables que llegan al registro `sel_o`.
- `A_SEL` va después de `A_IDLE` y antes de `A_CE` porque depende de `addr_r` y `we_r`, que se acaban de capturar, y porque `sel_o` debe cambiar con CE# en alto.
- `A_INIT` espera a que INICIALIZACIÓN termine. En el funcional esto es implícito: ACCESO empieza donde termina el fin `FIN → ACCESO` de INICIALIZACIÓN.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `init_done` | entrada | INICIALIZACIÓN | Las memorias están listas. | paso de `FIN → ACCESO` (INICIALIZACIÓN) al inicio de ACCESO |
| `req` | entrada | caja negra: `cs AND (rd OR wr)` | Petición de la CPU. | rombo `cs AND (rd OR wr) ?` |
| `we_r` | entrada | registro `we_r` | 1 = escritura, 0 = lectura. | rombo `we_r == 1 ?` |
| `T_DONE` | entrada | ESPERA | Fin de la espera. | fin de las esperas de `ACTIVAR_CHIP()` y `LIBERAR_CHIP(T_CPH)` |
| `DONE` | entrada | SERIAL | Fin del envío del opcode. | retorno de la llamada `SERIAL(TX, {OP, 24'b0}, 2)` |
| `done_dir`, `done_esc`, `done_lec` | entradas | DIRECCIONAMIENTO, ESCRITURA, LECTURA | Fin de cada función. | fin de las llamadas `DIRECCIONAMIENTO(...)`, `ESCRITURA(...)` y `LECTURA(...)` |
| `cap_ld` | salida | registros `addr_r`, `wdata_r`, `we_r` | Captura la petición. | `addr_r = addr ; wdata_r = wdata ; we_r = wr` |
| `busy_a` | salida | `wbusy`, `rbusy` | Transacción en curso. | `wbusy = wr ; rbusy = rd` (caja de captura) y `wbusy = 0 ; rbusy = 0` (caja final) |
| `sel_ld_dec` | salida | registro `sel_o` | Carga la memoria calculada. | llamada `sel = DECODIFICACIÓN(addr_r)` + `sel_o = sel` |
| `op_ld` | salida | registro `OP` | Carga `0x38` o `0xEB`. | `OP = we_r ? OP_WR : OP_RD` |
| `ce_on` | salida | registro `ce_n_o` | Baja CE#. | llamada `ACTIVAR_CHIP()` (caja `ce_n_o = 0`) |
| `ce_off` | salida | registro `ce_n_o` | Sube CE#. | llamada `LIBERAR_CHIP(T_CPH)` (caja `ce_n_o = 1`) |
| `t_go`, `t_sel` | salidas | ESPERA | Llamada a ESPERA. | `ESPERA(T_DEC)` de `ACTIVAR_CHIP` y `ESPERA(T_CPH)` de `LIBERAR_CHIP` |
| `start`, `dir`, `d_sel`, `ciclos` | salidas | SERIAL | Llamada a SERIAL. | llamada `SERIAL(TX, {OP, 24'b0}, 2)` |
| `go_dir` | salida | DIRECCIONAMIENTO | Llamada. | llamada `DIRECCIONAMIENTO(addr_r)` |
| `go_esc` | salida | ESCRITURA | Llamada. | llamada `ESCRITURA(...)` |
| `go_lec` | salida | LECTURA | Llamada. | llamada `palabra = LECTURA(...)` |
| `rdata_ld` | salida | registro `rdata` | Carga la palabra leída. | caja `rdata = palabra` |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `6_ACCESO`) |
|---|---|---|---|
| `A_INIT` | — | `init_done = 1` → `A_IDLE` | inicio y caja `declaración: addr_r = 0 ; ...` (valores de reset) |
| `A_IDLE` | `cap_ld` | `req = 1` → `A_SEL` | rombo `cs AND (rd OR wr) ?` + caja `addr_r = addr ; wdata_r = wdata ; we_r = wr ; ...` + caja final `wbusy = 0 ; rbusy = 0` |
| `A_SEL` | `busy_a`, `sel_ld_dec`, `op_ld` | → `A_CE` | llamada `sel = DECODIFICACIÓN(addr_r)` + caja `OP = we_r ? OP_WR : OP_RD` + caja de pines `sel_o = sel` |
| `A_CE` | `busy_a`, `ce_on`, `t_go`, `t_sel = DEC` | → `A_CE_W` | llamada `ACTIVAR_CHIP()` (caja `ce_n_o = 0` + llamada `ESPERA(T_DEC)`) |
| `A_CE_W` | `busy_a` | `T_DONE = 1` → `A_OP` | llamada `ACTIVAR_CHIP()` (espera de `ESPERA(T_DEC)`) |
| `A_OP` | `busy_a`, `start`, `dir = TX`, `d_sel = OP`, `ciclos = 2` | → `A_OP_W` | llamada `SERIAL(TX, {OP, 24'b0}, 2)` |
| `A_OP_W` | `busy_a` | `DONE = 1` → `A_DIR` | espera del retorno de `SERIAL(TX, {OP, 24'b0}, 2)` |
| `A_DIR` | `busy_a`, `go_dir` | → `A_DIR_W` | llamada `DIRECCIONAMIENTO(addr_r)` |
| `A_DIR_W` | `busy_a` | `done_dir = 1` y `we_r = 1` → `A_ESC`; `done_dir = 1` y `we_r = 0` → `A_LEC` | espera de `DIRECCIONAMIENTO` + rombo `we_r == 1 ?` |
| `A_ESC` | `busy_a`, `go_esc` | → `A_ESC_W` | llamada `ESCRITURA(...)` |
| `A_ESC_W` | `busy_a` | `done_esc = 1` → `A_CLOSE` | espera de la llamada `ESCRITURA(...)` |
| `A_LEC` | `busy_a`, `go_lec` | → `A_LEC_W` | llamada `palabra = LECTURA(...)` |
| `A_LEC_W` | `busy_a` | `done_lec = 1` → `A_RD` | espera de la llamada `LECTURA(...)` |
| `A_RD` | `busy_a`, `rdata_ld` | → `A_CLOSE` | caja `rdata = palabra` |
| `A_CLOSE` | `busy_a`, `ce_off`, `t_go`, `t_sel = CPH` | → `A_CPH_W` | llamada `LIBERAR_CHIP(T_CPH)` (caja `ce_n_o = 1` + llamada `ESPERA(T)`) |
| `A_CPH_W` | `busy_a` | `T_DONE = 1` → `A_IDLE` | llamada `LIBERAR_CHIP(T_CPH)` (espera de `ESPERA(T)`) |

### DECODIFICACIÓN
 
**Diagrama funcional:** `7_DECODIFICACION` · **No tiene diagrama de estados.**
 
Su única operación, la caja `sel = addr_r[24:23]`, toma dos bits de un registro y los entrega a otro: no hay pasos, esperas ni decisiones. En hardware es **lógica combinacional** (dos cables). Ocupa el mismo lugar que el bloque `comp` del ejemplo `SEND_N_LEDS`, que tampoco tiene FSM propia: es un bloque del datapath cuya salida usa la FSM de ACCESO (en `A_SEL`, con la orden `sel_ld_dec`).
 
| Elemento del funcional | Equivalente |
|---|---|
| caja `declaración: sel = 00` | sin equivalente: `sel` son cables (el valor de reset de `sel_o` está en `0_PROCESOS`) |
| caja `sel = addr_r[24:23]` | cables `addr_r[24]` → `sel[1]` y `addr_r[23]` → `sel[0]` |
| fin `FIN: devuelve sel` | la salida `sel` llega a la entrada del registro `sel_o` |

## DIRECCIONAMIENTO
 
**Diagrama de estados:** `E8_DIRECCIONAMIENTO` · **Diagrama funcional:** `8_DIRECCIONAMIENTO`

<p align="center">
  <img src="../Images/DIRECCIONAMIENTO_S.svg" alt="DIRECCIONAMIENTO_S function">
</p>
 
**Activación:** `go_dir` desde `A_DIR`, `P_DIR` · **Retorno:** `done_dir` hacia `A_DIR_W`, `P_DIR_W` · **Estado de reset:** `D_IDLE`
 
La caja `A = {1'b0, addr_r[22:2], 2'b00}` no genera estado: es una concatenación de cables que llega a la entrada `A` del selector `d_sel` de SERIAL. La caja `declaración: A = 24'b0` tampoco, porque `A` no es un registro.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `go_dir` | entrada | ACCESO, PAUSA_CEM | Pulso de inicio. | inicio `DIRECCIONAMIENTO(...)` |
| `DONE` | entrada | SERIAL | Fin del envío. | retorno de la llamada `SERIAL(TX, {A, 8'b0}, 6)` |
| `start`, `dir`, `d_sel`, `ciclos` | salidas | SERIAL | Llamada a SERIAL. | llamada `SERIAL(TX, {A, 8'b0}, 6)` |
| `done_dir` | salida | ACCESO, PAUSA_CEM | Pulso de fin. | fin |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `8_DIRECCIONAMIENTO`) |
|---|---|---|---|
| `D_IDLE` | — | `go_dir = 1` → `D_TX` | inicio, caja `declaración: A = 24'b0` y caja `A = {1'b0, addr_r[22:2], 2'b00}` (cables) |
| `D_TX` | `start`, `dir = TX`, `d_sel = A`, `ciclos = 6` | → `D_TX_W` | llamada `SERIAL(TX, {A, 8'b0}, 6)` |
| `D_TX_W` | — | `DONE = 1` → `D_FIN` | espera del retorno de `SERIAL(TX, {A, 8'b0}, 6)` |
| `D_FIN` | `done_dir` | → `D_IDLE` | fin `FIN: retorna` |
 
### ESCRITURA
 
**Diagrama de estados:** `E9_ESCRITURA` · **Diagrama funcional:** `9_ESCRITURA`

<p align="center">
  <img src="../Images/ESCRITURA_S.svg" alt="ESCRITURA_S function">
</p>
 
**Activación:** `go_esc` desde `A_ESC` · **Retorno:** `done_esc` hacia `A_ESC_W` · **Estado de reset:** `W_IDLE`
 
La caja `palabra_tx = {wdata_r[7:0], ...}` no genera estado: el reordenamiento de bytes es un cruce de cables que llega a la entrada `PTX` del selector `d_sel` de SERIAL. La caja `declaración: palabra_tx = 32'b0` tampoco, porque `palabra_tx` no es un registro.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `go_esc` | entrada | ACCESO | Pulso de inicio. | inicio `ESCRITURA(...)` |
| `done_pau` | entrada | PAUSA_CEM | Fin de la pausa. | fin de la llamada `PAUSA_CEM(...)` |
| `DONE` | entrada | SERIAL | Fin del envío. | retorno de la llamada `SERIAL(TX, palabra_tx, 8)` |
| `go_pau` | salida | PAUSA_CEM | Llamada. | llamada `PAUSA_CEM(...)` |
| `start`, `dir`, `d_sel`, `ciclos` | salidas | SERIAL | Llamada a SERIAL. | llamada `SERIAL(TX, palabra_tx, 8)` |
| `done_esc` | salida | ACCESO | Pulso de fin. | fin |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `9_ESCRITURA`) |
|---|---|---|---|
| `W_IDLE` | — | `go_esc = 1` → `W_PAU` | inicio, caja `declaración: palabra_tx = 32'b0` y caja `palabra_tx = {wdata_r[7:0], ...}` (cables) |
| `W_PAU` | `go_pau` | → `W_PAU_W` | llamada `PAUSA_CEM(...)` |
| `W_PAU_W` | — | `done_pau = 1` → `W_TX` | espera de la llamada `PAUSA_CEM(...)` |
| `W_TX` | `start`, `dir = TX`, `d_sel = PTX`, `ciclos = 8` | → `W_TX_W` | llamada `SERIAL(TX, palabra_tx, 8)` |
| `W_TX_W` | — | `DONE = 1` → `W_FIN` | espera del retorno de `SERIAL(TX, palabra_tx, 8)` |
| `W_FIN` | `done_esc` | → `W_IDLE` | fin `FIN: retorna` |
 
### LECTURA
 
**Diagrama de estados:** `E10_LECTURA` · **Diagrama funcional:** `10_LECTURA`

<p align="center">
  <img src="../Images/LECTURA_S.svg" alt="LECTURA_S function">
</p>
 
**Activación:** `go_lec` desde `A_LEC` · **Retorno:** `done_lec` hacia `A_LEC_W` · **Estado de reset:** `L_IDLE`
 
El reordenamiento de la caja `palabra = {rx[7:0], ...}` es un cruce de cables. `rx` es el valor que devuelve SERIAL, es decir, el contenido del registro `sr`: no necesita un registro propio. Lo único que genera es la orden `pal_ld`, que guarda el resultado en el registro `palabra` en el mismo estado en que se da el pulso de fin. ACCESO lo copia a `rdata` en el ciclo siguiente (`A_RD`), cuando el registro ya tiene el valor nuevo.
 
| Señal | Tipo | Viene de / va hacia | Qué hace | Operación del funcional que representa |
|---|---|---|---|---|
| `go_lec` | entrada | ACCESO | Pulso de inicio. | inicio `LECTURA(...)` |
| `DONE` | entrada | SERIAL | Fin de cada fase. | retorno de las llamadas `SERIAL(DUMMY, 32'b0, N_DUMMY)` y `rx = SERIAL(RX, 32'b0, 8)` |
| `done_pau` | entrada | PAUSA_CEM | Fin de la pausa. | fin de la llamada `PAUSA_CEM(...)` |
| `start`, `dir`, `d_sel`, `ciclos` | salidas | SERIAL | Llamadas a SERIAL. | llamadas `SERIAL(DUMMY, 32'b0, N_DUMMY)` y `rx = SERIAL(RX, 32'b0, 8)` |
| `go_pau` | salida | PAUSA_CEM | Llamada. | llamada `PAUSA_CEM(...)` |
| `pal_ld` | salida | registro `palabra` | Guarda la palabra reordenada. | caja `palabra = {rx[7:0], rx[15:8], ...}` (y `palabra = 32'b0` de la caja de declaración como valor de reset) |
| `done_lec` | salida | ACCESO | Pulso de fin. | fin `FIN: devuelve palabra` |
 
| Estado | Salidas activas | Transiciones | Viene de (funcional `10_LECTURA`) |
|---|---|---|---|
| `L_IDLE` | — | `go_lec = 1` → `L_DUM` | inicio y caja `declaración: palabra = 32'b0 ; rx = 32'b0` (valores de reset) |
| `L_DUM` | `start`, `dir = DUMMY`, `d_sel = CERO`, `ciclos = N_DUMMY` | → `L_DUM_W` | llamada `SERIAL(DUMMY, 32'b0, N_DUMMY)` |
| `L_DUM_W` | — | `DONE = 1` → `L_PAU` | espera del retorno de `SERIAL(DUMMY, 32'b0, N_DUMMY)` |
| `L_PAU` | `go_pau` | → `L_PAU_W` | llamada `PAUSA_CEM(...)` |
| `L_PAU_W` | — | `done_pau = 1` → `L_RX` | espera de la llamada `PAUSA_CEM(...)` |
| `L_RX` | `start`, `dir = RX`, `d_sel = CERO`, `ciclos = 8` | → `L_RX_W` | llamada `rx = SERIAL(RX, 32'b0, 8)` |
| `L_RX_W` | — | `DONE = 1` → `L_FIN` | espera del retorno de `rx = SERIAL(RX, 32'b0, 8)` |
| `L_FIN` | `pal_ld`, `done_lec` | → `L_IDLE` | caja `palabra = {rx[7:0], rx[15:8], ...}` y fin `FIN: devuelve palabra` |
 
## Resumen
 
| FSM | Diagrama de estados | Diagrama funcional | Estados | Tipo |
|---|---|---|---|---|
| CONTROLADOR (general) | `E0_GENERAL` | `0_PROCESOS` | 10 macroestados (una FSM cada uno) | general |
| RELOJ | `E1_RELOJ` | `1_RELOJ` | 2 | concurrente |
| ESPERA | `E2_ESPERA` | `2_ESPERA` | 3 | llamada |
| VIGILANTE_CEM | `E3_VIGILANTE_CEM` | `3_VIGILANTE_CEM` | 3 | concurrente |
| SERIAL | `E4_SERIAL` | `4_SERIAL` | 7 | llamada |
| PAUSA_CEM | `E5_PAUSA_CEM` | `11_PAUSA_CEM` | 12 | llamada |
| INICIALIZACIÓN | `E6_INICIALIZACION` | `5_INICIALIZACION` | 14 | principal (una vez) |
| ACCESO | `E7_ACCESO` | `6_ACCESO` | 16 | principal (permanente) |
| DECODIFICACIÓN | — | `7_DECODIFICACION` | — | combinacional |
| ACTIVAR_CHIP, LIBERAR_CHIP | — (en línea en `E5`, `E6` y `E7`) | `12_ACTIVAR_CHIP`, `13_LIBERAR_CHIP` | — | expandidas en línea |
| DIRECCIONAMIENTO | `E8_DIRECCIONAMIENTO` | `8_DIRECCIONAMIENTO` | 4 | llamada |
| ESCRITURA | `E9_ESCRITURA` | `9_ESCRITURA` | 6 | llamada |
| LECTURA | `E10_LECTURA` | `10_LECTURA` | 8 | llamada |

# **Paso a diagramas de bloques**

Esta sección es el paso del **dominio comportamental al estructural** del flujo de Gajski. Cada diagrama de estados se convierte en su FSM (bloque de control) más los componentes del datapath que ejecutan sus órdenes. Los diagramas de cada método y función se combinan al final en el diagrama general `B0`.

Todos los diagramas están en un solo archivo de draw.io (`SPIRAM_CTRL_diagramas_de_bloques.drawio`), una página por diagrama.

## Convención de dibujo

Se usa la disposición clásica de **datapath + unidad de control**:

- **Datapath arriba**, con el dato fluyendo de izquierda a derecha: entradas `D` a la izquierda de cada bloque y salidas `Q` a la derecha.
- **FSM en el centro.** Cada orden que la FSM da al datapath sube en línea recta hasta el **terminal exacto** del componente (`LD`, `CLR`, `INC`, `SET`, `SEL`), y cada bandera de un comparador baja hasta la FSM.
- **Otros módulos abajo** (bloques verdes), con los terminales del handshake (`go_…` / `done_…`, `start` / `DONE`, etc.).
- En `B0` y `B7`, parte del datapath también se dibuja **debajo** de la FSM; ahí las órdenes bajan en lugar de subir.

Las etiquetas verticales dentro de la FSM son los **nombres de las señales del diagrama de estados**. Así, cada línea se rastrea desde el terminal del componente hasta el nombre que tiene en el diagrama de estados.

### Nombres de los componentes

Cada componente se nombra con la **variable o expresión del diagrama funcional** que implementa: el registro `addr_r` implementa la variable `addr_r`, el contador `k` implementa `k = 0` y `k ++`, y el comparador `k == 2 ?` implementa el rombo con ese mismo texto. De este modo, ningún bloque aparece sin un origen en los diagramas anteriores.

Los únicos componentes que no tienen un nombre literal en el funcional son los que **implementan una operación** del funcional; cada uno indica cuál:

| Componente | Implementa |
|---|---|
| `MUX …` | Una selección del funcional: `T` (argumento de `ESPERA(T)`), `dato` (argumento de `SERIAL`), `OP = we_r ? OP_WR : OP_RD`, `oe = qpi ? 1111 : 0001`, y la elección `qpi = 1: sio_out = sr[31:28]` / `qpi = 0: sio_out[0] = sr[31]`. |
| Bloques grises de constantes | Constantes del funcional (`T_PWR`, opcodes, `0001`/`1111`, `32'b0`). |
| `CMD` (ROM) | La constante `CMD = {0x66, 0x99, 0x35}`, indexada con `k`. |
| `OR` y `AND` de RELOJ | `div_cnt = 0` (cuando lo pide la FSM o cuando la cuenta llega al final) y `sclk_tick = 1`. |
| `TRI ×4` | La unión de `sio_out`, `oe` y `sio_in` en los pines `sio_io`. |
| `cs AND (rd OR wr)` | El rombo `cs AND (rd OR wr) ?` de ACCESO. |
| `wbusy / rbusy` | Las asignaciones de `wbusy` y `rbusy` de INICIALIZACIÓN y ACCESO. |

### Formas y colores

| Forma | Significado |
|---|---|
| Rectángulo azul | FSM (`CTRL_…`), o la UNIDAD DE CONTROL en `B0`. |
| Rectángulo gris azulado | Registro o contador. |
| Rectángulo naranja | Registro compartido por varias FSM (`sel_o`, `ce_n_o`). |
| Trapecio | Multiplexor. Cada entrada indica su código de selección. |
| Hexágono o rectángulo amarillo | Comparador o lógica combinacional. |
| Rectángulo punteado | Cables: reordenamiento o concatenación de bits, sin lógica. |
| Rectángulo gris claro | Constantes o ROM. |
| Rectángulo verde | Otro módulo (método o función), con los terminales que intercambia. |
| Rectángulo blanco redondeado | Entrada o salida externa, o **etiqueta de red**. |
| Punto negro | Unión: la línea se ramifica. Dos líneas que se cruzan sin punto no están conectadas. |
| Señal con `*` | Orden que solo se ejecuta cuando `sclk_tick = 1` (AND a la salida de `CTRL_SERIAL`). |

**Etiquetas de red.** Cuando una conexión cruzaría todo el diagrama, se dibuja como dos etiquetas con el mismo nombre de señal (una con `→` donde sale y otra con `←` donde llega). Dos etiquetas con el mismo nombre son el mismo cable.

## Archivos y correspondencia

| Página (draw.io) | Diagrama de estados | Diagrama funcional |
|---|---|---|
| `B0 SPIRAM_CTRL` (general) | `E0_GENERAL` (y todos) | `0_PROCESOS` (y todos) |
| `B1 RELOJ` | `E1_RELOJ` | `1_RELOJ` |
| `B2 ESPERA` | `E2_ESPERA` | `2_ESPERA` |
| `B3 VIGILANTE_CEM` | `E3_VIGILANTE_CEM` | `3_VIGILANTE_CEM` |
| `B4 SERIAL` | `E4_SERIAL` | `4_SERIAL` |
| `B5 PAUSA_CEM` | `E5_PAUSA_CEM` | `11_PAUSA_CEM` |
| `B6 INICIALIZACIÓN` | `E6_INICIALIZACION` | `5_INICIALIZACION` |
| `B7 ACCESO` | `E7_ACCESO` | `6_ACCESO` |
| `B8 DECODIFICACIÓN` | — (combinacional) | `7_DECODIFICACION` |
| `B9 DIRECCIONAMIENTO` | `E8_DIRECCIONAMIENTO` | `8_DIRECCIONAMIENTO` |
| `B10 ESCRITURA` | `E9_ESCRITURA` | `9_ESCRITURA` |
| `B11 LECTURA` | `E10_LECTURA` | `10_LECTURA` |
| — (en línea en `B5`, `B6` y `B7`) | — (en línea en `E5`, `E6` y `E7`) | `12_ACTIVAR_CHIP`, `13_LIBERAR_CHIP` |

En cada tabla siguiente, la columna **"Señales de la FSM"** usa los nombres exactos del diagrama de estados, y la columna **"Funcional"** cita el elemento del diagrama funcional por su texto.

---

## Métodos

### B1 · RELOJ

<p align="center">
  <img src="../Images/RELOJ_B.svg" alt="RELOJ_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_RELOJ` | FSM | entrada `en`; salidas `div_en`, `div_clr`, `tick_en` | diagrama `E1_RELOJ` |
| `div_cnt` | contador · 4 bits | `div_en` → `INC` | caja `div_cnt ++ ; sclk_tick = 0` |
| `OR` | compuerta | `div_clr` → entrada; `tc` → entrada; salida → `div_cnt.CLR` | `div_cnt = 0` de la caja de la rama NO de `en == 1 ?` y de la caja `div_cnt = 0 ; sclk_tick = 1` |
| `div_cnt == DIV_H − 1 ?` | comparador | salida `tc` | rombo `div_cnt == DIV_H - 1 ?` |
| `AND` | compuerta | `tick_en` y `tc` → salida `sclk_tick` | `sclk_tick = 1` |
| SERIAL (módulo) | — | `en` | quien activa el reloj |

### B2 · ESPERA

<p align="center">
  <img src="../Images/ESPERA_B.svg" alt="ESPERA_B function">
</p>

Las constantes se guardan ya restadas (`T − 1`), así el comparador implementa directamente el rombo `cnt_t == T - 1 ?`.

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_ESPERA` | FSM | entradas `t_go`, `z_t`; salidas `tlim_ld`, `t_clr`, `t_inc`, `T_DONE` | diagrama `E2_ESPERA` |
| `T − 1` | constantes | — | constantes `T_PWR`, `T_DEC`, `T_GAP`, `T_CPH` |
| `MUX T` | multiplexor 4:1 · 12 bits | `SEL` ← `t_sel` (de la FSM que llama) | argumento `T` de la llamada `ESPERA(T)` |
| `T` | registro · 12 bits | `tlim_ld` → `LD` | recepción del parámetro `T` |
| `cnt_t` | contador · 12 bits | `t_clr` → `CLR`, `t_inc` → `INC` | `cnt_t = 0` y caja `cnt_t ++` |
| `cnt_t == T − 1 ?` | comparador | salida `z_t` | rombo `cnt_t == T - 1 ?` |
| FSM que llama (módulo) | — | `t_go`, `T_DONE` | llamadas `ESPERA(...)` de INICIALIZACIÓN, ACTIVAR_CHIP y LIBERAR_CHIP (estas dos, expandidas en línea en INICIALIZACIÓN, ACCESO y PAUSA_CEM) |

### B3 · VIGILANTE_CEM

<p align="center">
  <img src="../Images/VIGILANTE_CEM_B.svg" alt="VIGILANTE_CEM_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_VIGILANTE` | FSM | entradas `ce_n_o`, `z_cem`; salidas `cem_clr`, `cem_inc`, `t_cem` | diagrama `E3_VIGILANTE_CEM` |
| `cem_cnt` | contador · 7 bits | `cem_clr` → `CLR`, `cem_inc` → `INC` | `cem_cnt = 0` y caja `cem_cnt ++ ; t_cem = 0` |
| `cem_cnt == T_CEM_LIM ?` | comparador | salida `z_cem` | rombo `cem_cnt == T_CEM_LIM ?` |
| registro `ce_n_o` (módulo) | — | `ce_n_o` | rombo `ce_n_o == 1 ?` |
| PAUSA_CEM (módulo) | — | `t_cem` | caja `t_cem = 1` |

### B4 · SERIAL

<p align="center">
  <img src="../Images/SERIAL_B.svg" alt="SERIAL_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_SERIAL` | FSM | entradas `start`, `dir`, `z_last`, `sclk_tick`; salidas `ciclos_ld`, `cnt_clr`, `cnt_inc*`, `sr_ld`, `sr_sh*`, `sio_ld*`, `oe_tx`, `oe_off`, `sclk_hi*`, `sclk_lo*`, `en`, `DONE` | diagrama `E4_SERIAL` |
| `MUX dato` | multiplexor 5:1 · 32 bits | `SEL` ← `d_sel` (de la FSM que llama) | argumento `dato` de la llamada `SERIAL(dir, dato, ciclos)` |
| `ciclos` | registro · 4 bits | `ciclos_ld` → `LD` | recepción del parámetro `ciclos` |
| `cnt` | contador · 4 bits | `cnt_clr` → `CLR`, `cnt_inc*` → `INC` | `cnt = 0` y `cnt ++` |
| `cnt == ciclos ?` | comparador | salida `z_last` | rombo `cnt == ciclos ?` (anticipado un ciclo: `cnt + 1 == ciclos`) |
| `sr` | registro de desplazamiento · 32 bits | `sr_ld` → `LD`, `sr_sh*` → `SH`; `qpi` elige 1 o 4 bits | `sr = dato` y `sr = {sr[27:0], sio_in[3:0]}` / `{sr[30:0], sio_in[1]}` |
| `MUX sio_out` | multiplexor 2:1 · 4 bits | `SEL` ← `qpi` | `qpi = 1: sio_out = sr[31:28]` / `qpi = 0: sio_out[0] = sr[31]` |
| `sio_out` | registro · 4 bits | `sio_ld*` → `LD` | variable `sio_out` |
| `oe` (constantes) y `MUX oe` | constantes y multiplexor 2:1 | `SEL` ← `qpi` | `oe = qpi ? 1111 : 0001` |
| `oe` | registro · 4 bits · reset `1111` | `oe_tx` → `LD`, `oe_off` → `CLR` | variable `oe` |
| `sclk_o` | registro · 1 bit | `sclk_hi*` → `SET`, `sclk_lo*` → `CLR` | `sclk_o = 1` y `sclk_o = 0` |
| `TRI ×4` | buffers tri-estado | — | pines `sio_io`: `oe` habilita `sio_out`; `sio_in` vuelve a `sr` |
| FSM que llama (módulo) | — | `start`, `dir`, `DONE` | la llamada `SERIAL(dir, dato, ciclos)` (pulso `start`), el rombo `dir == TX ?` y el fin `FIN: devuelve sr` (pulso `DONE`) |
| RELOJ (módulo) | — | `en`, `sclk_tick` | `en = 1` / `en = 0` y rombos `sclk_tick == 1 ?` |

`sio_out` es un registro (y no un cable desde `sr`) para que el dato no cambie en el mismo flanco de subida de SCLK, como exige el tiempo de retención `tHD` de la memoria.

## Funciones

### B5 · PAUSA_CEM

<p align="center">
  <img src="../Images/PAUSA_CEM_B.svg" alt="PAUSA_CEM_B function">
</p>

PAUSA_CEM no tiene datapath propio: sube y baja `ce_n_o` (llamadas `LIBERAR_CHIP(T_CPH)` y `ACTIVAR_CHIP()`, expandidas en línea en su FSM) y reenvía el encabezado usando SERIAL, ESPERA y DIRECCIONAMIENTO. El opcode se reenvía con `d_sel = OP`, que toma el registro `OP` de ACCESO.

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_PAUSA` | FSM | ver diagrama | diagrama `E5_PAUSA_CEM` |
| `ce_n_o` | registro compartido · 1 bit · reset 1 | `ce_off` → `SET`, `ce_on` → `CLR` | llamadas `LIBERAR_CHIP(T_CPH)` y `ACTIVAR_CHIP()` (cajas `ce_n_o = 1` y `ce_n_o = 0` de `13_LIBERAR_CHIP` y `12_ACTIVAR_CHIP`) |
| ESCRITURA / LECTURA (módulo) | — | `go_pau`, `done_pau` | inicio y fin de `PAUSA_CEM(...)` |
| VIGILANTE_CEM (módulo) | — | `t_cem` | rombo `t_cem == 1 ?` |
| ACCESO (módulo) | — | `we_r` | rombo `we_r == 0 ?` |
| ESPERA, SERIAL, DIRECCIONAMIENTO (módulos) | — | `t_go`, `t_sel`, `T_DONE`; `start`, `dir`, `d_sel`, `ciclos`, `DONE`; `go_dir`, `done_dir` | `ESPERA(T)` de `LIBERAR_CHIP(T_CPH)`, `ESPERA(T_DEC)` de `ACTIVAR_CHIP()`, llamadas `SERIAL(TX, {OP, 24'b0}, 2)`, `SERIAL(DUMMY, 32'b0, N_DUMMY)`, `DIRECCIONAMIENTO(...)` |

### B6 · INICIALIZACIÓN

<p align="center">
  <img src="../Images/INICIALIZACIÓN_B.svg" alt="INICIALIZACIÓN_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_INIT` | FSM | ver diagrama | diagrama `E6_INICIALIZACION` |
| `k` | contador · 2 bits | `k_clr` → `CLR`, `k_inc` → `INC` | `k = 0` y caja `k ++` |
| `k == 2 ?` | comparador | salida `z_k` | rombo `k == 2 ?` |
| `CMD` | ROM · 3 × 8 bits | — | constante `CMD = {0x66, 0x99, 0x35}` |
| `{CMD[k], 24'b0}` | cables | — | argumento `dato` de `SERIAL(TX, {CMD[k], 24'b0}, 8)` |
| `chip` | contador · 2 bits | `chip_clr` → `CLR`, `chip_inc` → `INC` | `chip = 0` y `chip ++` |
| `chip == 3 ?` | comparador | salida `z_chip` | rombo `chip == 3 ?` |
| `sel_o` | registro compartido · 2 bits · reset `00` | `sel_ld_chip` → `LD_CHIP`, `sel_clr` → `CLR` | cajas `sel_o = chip` y `sel_o = 00` |
| `qpi` | registro · 1 bit · reset 0 | `qpi_set` → `SET` | `qpi = 1` |
| `ce_n_o` | registro compartido · 1 bit · reset 1 | `ce_off` → `SET`, `ce_on` → `CLR` | caja inicial `ce_n_o = 1` y llamadas `LIBERAR_CHIP(T_GAP)` y `ACTIVAR_CHIP()` (cajas `ce_n_o = 1` y `ce_n_o = 0` de `13_LIBERAR_CHIP` y `12_ACTIVAR_CHIP`) |
| Interfaz CPU (módulo) | — | `reset` | rombo `¿reset liberado?` |
| ESPERA, SERIAL (módulos) | — | `t_go`, `t_sel`, `T_DONE`; `start`, `dir`, `d_sel`, `ciclos`, `DONE` | llamadas `ESPERA(T_PWR)` y `SERIAL(...)`, y las esperas de `ACTIVAR_CHIP()` y `LIBERAR_CHIP(T_GAP)` |
| ACCESO (módulo) | — | `init_done`, `busy_i` | fin `FIN → ACCESO`; `wbusy`, `rbusy` |

### B7 · ACCESO

<p align="center">
  <img src="../Images/ACCESO_B.svg" alt="ACCESO_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_ACCESO` | FSM | ver diagrama | diagrama `E7_ACCESO` |
| `cs AND (rd OR wr)` | lógica combinacional | salida `req` | rombo `cs AND (rd OR wr) ?` |
| `addr_r`, `wdata_r`, `we_r` | registros · 25, 32 y 1 bits | `cap_ld` → `LD` de los tres | caja `addr_r = addr ; wdata_r = wdata ; we_r = wr` |
| `opcodes` y `MUX OP` | constantes y multiplexor 2:1 · 8 bits | `SEL` ← `we_r` | `OP = we_r ? OP_WR : OP_RD`, con `OP_RD = 0xEB`, `OP_WR = 0x38` |
| `OP` | registro · 8 bits | `op_ld` → `LD` | variable `OP` |
| `{OP, 24'b0}` | cables | — | argumento `dato` de `SERIAL(TX, {OP, 24'b0}, 2)` |
| `rdata` | registro · 32 bits | `rdata_ld` → `LD` | caja `rdata = palabra` |
| `wbusy / rbusy` | lógica combinacional | `busy_a`, `a_idle` | `wbusy = wr ; rbusy = rd` (captura) y `wbusy = 0 ; rbusy = 0` |
| `sel_o` | registro compartido | `sel_ld_dec` → `LD_DEC` | caja de pines `sel_o = sel` |
| `ce_n_o` | registro compartido | `ce_off` → `SET`, `ce_on` → `CLR` | llamadas `ACTIVAR_CHIP()` y `LIBERAR_CHIP(T_CPH)` (cajas `ce_n_o = 0` y `ce_n_o = 1` de `12_ACTIVAR_CHIP` y `13_LIBERAR_CHIP`) |
| INICIALIZACIÓN, ESPERA, SERIAL, DIRECCIONAMIENTO, ESCRITURA, LECTURA (módulos) | — | `init_done`; `t_go`, `t_sel`, `T_DONE`; `start`, `dir`, `d_sel`, `ciclos`, `DONE`; `go_dir`/`done_dir`, `go_esc`/`done_esc`, `go_lec`/`done_lec` | las llamadas del funcional (las esperas de `ACTIVAR_CHIP()` y `LIBERAR_CHIP(T_CPH)` también usan ESPERA) |

`a_idle` vale 1 cuando la FSM está en el estado `A_IDLE`. Es el término `A_IDLE` de las ecuaciones de `wbusy` y `rbusy` en `Diagramas_de_estados.md`: sube `busy` en el mismo ciclo en que llega la petición.

### B8 · DECODIFICACIÓN

<p align="center">
  <img src="../Images/DECODIFICACIÓN_B.svg" alt="DECODIFICACIÓN_B function">
</p>

| Componente | Tipo | Funcional |
|---|---|---|
| `sel = addr_r[24:23]` | cables: `addr_r[24]` → `sel[1]`, `addr_r[23]` → `sel[0]` | caja `sel = addr_r[24:23]` |

No tiene FSM: es lógica combinacional, igual que el bloque `comp` del ejemplo `SEND_N_LEDS`. Su salida llega a la entrada `D_SEL` del registro `sel_o`.

### B9 · DIRECCIONAMIENTO

<p align="center">
  <img src="../Images/DIRECCIONAMIENTO_B.svg" alt="DIRECCIONAMIENTO_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_DIR` | FSM | ver diagrama | diagrama `E8_DIRECCIONAMIENTO` |
| `A = {1'b0, addr_r[22:2], 2'b00}` | cables · salida `{A, 8'b0}` | — | caja `A = {1'b0, addr_r[22:2], 2'b00}` y argumento de `SERIAL(TX, {A, 8'b0}, 6)` |

`CTRL_DIR` no controla componentes propios: su único dato son cables. Su llamada a SERIAL elige `d_sel = A` (`011`) y `ciclos = 6`.

### B10 · ESCRITURA

<p align="center">
  <img src="../Images/ESCRITURA_B.svg" alt="ESCRITURA_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_ESC` | FSM | ver diagrama | diagrama `E9_ESCRITURA` |
| `palabra_tx` | cables (reordenamiento de bytes) | — | caja `palabra_tx = {wdata_r[7:0], ...}` |

Su llamada a SERIAL elige `d_sel = PTX` (`100`) y `ciclos = 8`.

### B11 · LECTURA

<p align="center">
  <img src="../Images/LECTURA_B.svg" alt="LECTURA_B function">
</p>

| Componente | Tipo | Señales de la FSM | Funcional |
|---|---|---|---|
| `CTRL_LEC` | FSM | ver diagrama | diagrama `E10_LECTURA` |
| `swap(sr)` | cables (reordenamiento de bytes) | — | reordenamiento de la caja `palabra = {rx[7:0], ...}`; `rx` es el valor devuelto por SERIAL, que en hardware es el registro `sr` |
| `palabra` | registro · 32 bits | `pal_ld` → `LD` | variable `palabra` |

## B0 · Diagrama general

<p align="center">
  <img src="../Images/SPIRAM_CTRL_B.svg" alt="SPIRAM_CTRL_B function">
</p>

`B0` combina los once diagramas anteriores.

- **UNIDAD DE CONTROL:** agrupa las seis FSM de las funciones (INICIALIZACIÓN, ACCESO, DIRECCIONAMIENTO, ESCRITURA, LECTURA y PAUSA_CEM), igual que el bloque `CRTL` de los ejemplos. Las llamadas entre esas FSM (`go_…` / `done_…`) y las compuertas OR que combinan sus salidas de llamada quedan dentro del bloque; se ven en los diagramas `B5` a `B11`.
- **Métodos como módulos verdes:** SERIAL, RELOJ, VIGILANTE_CEM y ESPERA tienen su propio control y datapath, como `SPI_TX` y `D_COUNT` en el ejemplo de la pantalla OLED. Su interior está en `B1` a `B4`.
- **Datapath superior:** interfaz con la CPU, opcode, cables que alimentan `MUX dato`, SERIAL y el camino de lectura (`swap(sr)`, `palabra`, `rdata`).
- **Datapath inferior:** lógica `wbusy / rbusy`, contadores de inicialización, ROM de comandos, registros `sel_o`, `ce_n_o` y `qpi`, VIGILANTE_CEM y ESPERA.

Las señales de la UNIDAD DE CONTROL tienen los mismos nombres que en los diagramas de estados; cada una aparece en la tabla del diagrama individual correspondiente.

**Correspondencia con los procesos de `0_PROCESOS`:** P1 (proceso principal) es la UNIDAD DE CONTROL más los módulos SERIAL y ESPERA, que son subrutinas de P1 sintetizadas como FSM con handshake. P2 es el módulo RELOJ y P3 el módulo VIGILANTE_CEM. Las señales compartidas `en`, `sclk_tick`, `ce_n_o` y `t_cem` son las líneas que conectan esos módulos. ACTIVAR_CHIP y LIBERAR_CHIP no son módulos: se expanden en línea dentro de las FSM de INICIALIZACIÓN, ACCESO y PAUSA_CEM, por eso no tienen página propia; su huella física es el registro `ce_n_o` (entradas `SET`/`CLR`) y las llamadas a ESPERA.

**Etiquetas de red usadas en `B0`:** `sel` (de DECODIFICACIÓN a `sel_o`), `{CMD[k], 24'b0}` (de la ROM a `MUX dato`), `qpi` (del registro a SERIAL), y `we_r`, `req`, `rd`, `wr` (hacia la lógica `wbusy / rbusy`).

## Correspondencia con la caja negra

| Línea de la caja negra | Componente en `B0` |
|---|---|
| `clk` | todos los registros, contadores y FSM (no se dibuja) |
| `reset` | UNIDAD DE CONTROL y valores de reset de los registros |
| `cs`, `rd`, `wr` | `cs AND (rd OR wr)`, lógica `wbusy / rbusy`; `wr` también a `we_r` |
| `addr[24:0]` | registro `addr_r` |
| `wdata[31:0]` | registro `wdata_r` |
| `rdata[31:0]` | registro `rdata` |
| `wbusy`, `rbusy` | lógica `wbusy / rbusy` |
| `sel_o[1:0]` | registro `sel_o` → SN74HCS138 A1 (pin 2), A0 (pin 1) |
| `ce_n_o` | registro `ce_n_o` → SN74HCS138 G0# (pin 4) |
| `sclk_o` | registro `sclk_o` (dentro de SERIAL) → memorias, pin 6 |
| `sio_io[3:0]` | `TRI ×4` (dentro de SERIAL) → memorias, pines 5, 2, 3, 7 |

## Correspondencia con el ![diagrama de bloques inicial planteado](../Images/Expanded_Box.svg) del README: posteriomente modificado y removido del documento.

| Bloque inicial | En qué se convirtió |
|---|---|
| FSM (control) | UNIDAD DE CONTROL (seis FSM de funciones) + `CTRL_SERIAL`, `CTRL_RELOJ`, `CTRL_ESPERA`, `CTRL_VIGILANTE` |
| Temporizadores | ESPERA (`B2`) y VIGILANTE_CEM (`B3`) |
| Señal `t_CEM` | `t_cem`, de VIGILANTE_CEM a la UNIDAD DE CONTROL (PAUSA_CEM) |
| Señal `t_cph` | llamada a ESPERA con `t_sel = CPH` |
| Decodificador de direcciones | `sel = addr_r[24:23]` (cables), registros `sel_o` y `ce_n_o` |
| Registros de interfaz y comunicación | `addr_r`, `wdata_r`, `we_r`, `OP`, `rdata`, `palabra`, `palabra_tx`, `swap(sr)` |
| Bloque de desplazamiento y serialización | `MUX dato`, `sr`, `cnt`, `ciclos`, `cnt == ciclos ?` (dentro de SERIAL) |
| Generador SCLK | RELOJ (`B1`) y registro `sclk_o` |
| Controlador de buffers tri-estado | `MUX oe`, registro `oe`, `MUX sio_out`, registro `sio_out`, `TRI ×4` |
| `ctrl_bus[4:0]` | reemplazado por las señales de handshake y las órdenes de cada FSM, cada una con nombre propio |
