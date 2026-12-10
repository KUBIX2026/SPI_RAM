`timescale 1ns/1ps
`default_nettype none
// =============================================================================
// perip_spiram.v
// Periférico SPI-RAM de la consola: envoltorio CSR de spiram_ctrl.
// Región asignada: 0x00410000 - 0x0041FFFF (mapa de 2026_1/README.md). En
// basic_circuits/test_peripherals/rtl/SOC.v la selecciona cs[4].
//
// El bus CSR del SoC no tiene señales de ocupado (mem_rbusy = mem_wbusy = 0),
// así que la CPU no puede esperar dentro de un lw/sw. La lectura o escritura
// de la RAM se hace por registros: el firmware escribe la dirección y el dato,
// da la orden en CTRL y consulta STATUS hasta que BUSY = 0.
//
//   Desplaz. Registro  Acceso  Descripción
//   0x00     ADDR      R/W     [24:0] dirección de byte en los 32 MB
//                              (bits [1:0] ignorados: palabras alineadas)
//   0x04     WDATA     R/W     palabra a escribir
//   0x08     CTRL      R/W     escribir 1 en bit 0 = leer, en bit 1 = escribir
//                              (con los dos bits, escribe; se ignora si
//                              BUSY = 1); al leer, devuelve la orden pendiente
//   0x0C     RDATA     R       última palabra leída
//   0x10     STATUS    R       bit 0 BUSY (orden pendiente o en curso,
//                              incluida la inicialización), bit 1 WBUSY,
//                              bit 2 RBUSY
//
// Con cs = 0, o con un desplazamiento fuera de la tabla (0x14 - 0x1C), las
// escrituras no cambian nada y d_out vale 0. Solo se decodifican addr[4:0]:
// dentro de la región, la tabla se repite cada 32 bytes. Las escrituras son
// siempre de palabra completa (wr = |mem_wmask): usar sw, no sb ni sh.
//
// Igual que perip_test / perip_uart: decodificador de direcciones (s),
// registros de escritura (s[i] & wr), el núcleo y un MUX registrado hacia
// d_out (válido en el ciclo siguiente a rd, que es cuando lo lee la CPU).
// =============================================================================
module perip_spiram #(
    parameter DIV_H     = 1,
    parameter T_PWR     = 4050,
    parameter T_DEC     = 2,
    parameter T_GAP     = 2,
    parameter T_CPH     = 2,
    parameter T_CEM_LIM = 88,
    parameter N_DUMMY   = 6
) (
    input  wire        clk,
    input  wire        rst,             // activo en alto (el SoC conecta !resetn)
    input  wire [31:0] d_in,
    input  wire        cs,
    input  wire [4:0]  addr,
    input  wire        rd,
    input  wire        wr,
    output reg  [31:0] d_out,
    // pines
    output wire        sclk_o,
    inout  wire [3:0]  sio_io,
    output wire        ce_n_o,
    output wire [1:0]  sel_o
);
    localparam ADDR_ADDR   = 5'h00,
               ADDR_WDATA  = 5'h04,
               ADDR_CTRL   = 5'h08,
               ADDR_RDATA  = 5'h0C,
               ADDR_STATUS = 5'h10;

    // ---------------------------------------------- decodificador de direcciones
    reg [4:0] s;
    always @(*) begin
        s = 5'b00000;
        if (cs) begin
            case (addr)
                ADDR_ADDR:   s = 5'b00001;
                ADDR_WDATA:  s = 5'b00010;
                ADDR_CTRL:   s = 5'b00100;
                ADDR_RDATA:  s = 5'b01000;
                ADDR_STATUS: s = 5'b10000;
                default:     s = 5'b00000;
            endcase
        end
    end

    // --------------------------------------------------- registros de escritura
    reg  [24:0] reg_addr;
    reg  [31:0] reg_wdata;
    reg         pend;                   // orden pendiente (aún no aceptada)
    reg         pend_we;                // 1 = escritura, 0 = lectura
    wire [31:0] rdata;
    wire        wbusy, rbusy;
    wire        ocupado = wbusy | rbusy;

    always @(posedge clk) begin
        if (rst) begin
            reg_addr  <= 25'd0;
            reg_wdata <= 32'd0;
            pend      <= 1'b0;
            pend_we   <= 1'b0;
        end else begin
            if (s[0] & wr) reg_addr  <= d_in[24:0];
            if (s[1] & wr) reg_wdata <= d_in;
            // La orden se mantiene hasta que el controlador la acepta: en
            // A_IDLE la petición sube wbusy / rbusy en el mismo ciclo.
            if (pend & ocupado)
                pend <= 1'b0;
            else if (s[2] & wr & ~pend & ~ocupado & (d_in[1] | d_in[0])) begin
                pend    <= 1'b1;
                pend_we <= d_in[1];
            end
        end
    end

    // ------------------------------------------------------- núcleo (B0)
    spiram_ctrl #(
        .DIV_H(DIV_H), .T_PWR(T_PWR), .T_DEC(T_DEC), .T_GAP(T_GAP),
        .T_CPH(T_CPH), .T_CEM_LIM(T_CEM_LIM), .N_DUMMY(N_DUMMY)
    ) u_spiram_ctrl (
        .clk(clk), .reset(rst),
        .cs(pend), .rd(pend & ~pend_we), .wr(pend & pend_we),
        .addr(reg_addr), .wdata(reg_wdata),
        .rdata(rdata), .wbusy(wbusy), .rbusy(rbusy),
        .sclk_o(sclk_o), .sio_io(sio_io), .ce_n_o(ce_n_o), .sel_o(sel_o)
    );

    // ------------------------------------------------- MUX de salida (d_out)
    always @(posedge clk) begin
        if (rst)
            d_out <= 32'd0;
        else case (s)
            5'b00001: d_out <= {7'd0, reg_addr};
            5'b00010: d_out <= reg_wdata;
            5'b00100: d_out <= {30'd0, pend & pend_we, pend & ~pend_we};
            5'b01000: d_out <= rdata;
            5'b10000: d_out <= {29'd0, rbusy, wbusy, pend | ocupado};
            default:  d_out <= 32'd0;
        endcase
    end

endmodule
`default_nettype wire
