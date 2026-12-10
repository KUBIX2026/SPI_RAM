`timescale 1ns/1ps
// =============================================================================
// spiram_ctrl_TB.v · Testbench automático del controlador completo (B0)
// Conecta spiram_ctrl con el modelo del SN74HCS138 y cuatro modelos de la
// APS6404L, igual que en la placa. Usa dos copias del controlador con el
// mismo estímulo de la CPU:
//   dut    parámetros del diseño (T_CEM_LIM = 88): camino normal, sin pausas;
//   dut_p  T_CEM_LIM = 12: el aviso de VIGILANTE_CEM llega en cada
//          transacción y se ejerce PAUSA_CEM en escritura y en lectura.
// Comprueba:
//   - inicialización: cada memoria recibe 0x66, 0x99, 0x35 y queda en QPI,
//     sin violar el tiempo de encendido, tCPH, tRST ni el modo SPI 0;
//   - escritura y lectura de palabras en las 4 memorias (inicio, mitad y
//     final de cada una), con el orden de bytes correcto dentro de la memoria;
//   - que cada palabra llega solo a la memoria que le corresponde;
//   - CE# en bajo menos de 4 us (tCEM conservador del diseño) y que A1/A0
//     del 138 nunca cambian con el decodificador habilitado.
// =============================================================================
module spiram_ctrl_TB;
    reg         clk, reset, cs, rd, wr;
    reg  [24:0] addr;
    reg  [31:0] wdata;
    integer     errores;

    // ------------------------------------------------------- dut (normal)
    wire [31:0] rdata;
    wire        wbusy, rbusy, sclk_o, ce_n_o;
    wire [1:0]  sel_o;
    wire [3:0]  sio;
    wire [7:0]  y_n;

    spiram_ctrl dut (
        .clk(clk), .reset(reset), .cs(cs), .rd(rd), .wr(wr), .addr(addr), .wdata(wdata),
        .rdata(rdata), .wbusy(wbusy), .rbusy(rbusy),
        .sclk_o(sclk_o), .sio_io(sio), .ce_n_o(ce_n_o), .sel_o(sel_o)
    );
    sn74hcs138_modelo dec (.a0(sel_o[0]), .a1(sel_o[1]), .a2(1'b0),
                           .g1(1'b1), .g2a_n(ce_n_o), .g2b_n(1'b0), .y_n(y_n));
    aps6404l_modelo #(.ID(0)) m0 (.ce_n(y_n[0]), .sclk(sclk_o), .sio(sio));
    aps6404l_modelo #(.ID(1)) m1 (.ce_n(y_n[1]), .sclk(sclk_o), .sio(sio));
    aps6404l_modelo #(.ID(2)) m2 (.ce_n(y_n[2]), .sclk(sclk_o), .sio(sio));
    aps6404l_modelo #(.ID(3)) m3 (.ce_n(y_n[3]), .sclk(sclk_o), .sio(sio));
    pullup (sio[0]);  pullup (sio[1]);  pullup (sio[2]);  pullup (sio[3]);

`ifdef BENCH
    // Solo en la simulación RTL (make sim): la netlist sintetizada no tiene
    // parámetros ni jerarquía interna, así que en make sim_post_syn se prueba
    // solo el dut con los parámetros del diseño.
    // ------------------------------------------- dut_p (pausa en cada acceso)
    wire [31:0] rdata_p;
    wire        wbusy_p, rbusy_p, sclk_p, ce_n_p;
    wire [1:0]  sel_p;
    wire [3:0]  sio_p;
    wire [7:0]  y_n_p;

    spiram_ctrl #(.T_CEM_LIM(12)) dut_p (
        .clk(clk), .reset(reset), .cs(cs), .rd(rd), .wr(wr), .addr(addr), .wdata(wdata),
        .rdata(rdata_p), .wbusy(wbusy_p), .rbusy(rbusy_p),
        .sclk_o(sclk_p), .sio_io(sio_p), .ce_n_o(ce_n_p), .sel_o(sel_p)
    );
    sn74hcs138_modelo dec_p (.a0(sel_p[0]), .a1(sel_p[1]), .a2(1'b0),
                             .g1(1'b1), .g2a_n(ce_n_p), .g2b_n(1'b0), .y_n(y_n_p));
    aps6404l_modelo #(.ID(4)) p0 (.ce_n(y_n_p[0]), .sclk(sclk_p), .sio(sio_p));
    aps6404l_modelo #(.ID(5)) p1 (.ce_n(y_n_p[1]), .sclk(sclk_p), .sio(sio_p));
    aps6404l_modelo #(.ID(6)) p2 (.ce_n(y_n_p[2]), .sclk(sclk_p), .sio(sio_p));
    aps6404l_modelo #(.ID(7)) p3 (.ce_n(y_n_p[3]), .sclk(sclk_p), .sio(sio_p));
    pullup (sio_p[0]);  pullup (sio_p[1]);  pullup (sio_p[2]);  pullup (sio_p[3]);

`endif

    always #18.519 clk = ~clk;

    // pausas ejecutadas (estado P_CEOFF de PAUSA_CEM)
    integer n_pausas, n_pausas_p;
`ifdef BENCH
    always @(posedge clk) begin
        if (dut.u_pausa_cem.ce_off)   n_pausas   = n_pausas + 1;
        if (dut_p.u_pausa_cem.ce_off) n_pausas_p = n_pausas_p + 1;
    end
`else
    wire [31:0] rdata_p = rdata;          // sin dut_p: se compara el dut consigo mismo
    wire        wbusy_p = 1'b0, rbusy_p = 1'b0;
`endif

    // ------------------------------------------------------------- utilidades
    function [7:0] byte_de;              // byte guardado en la memoria del dut
        input integer modelo;            // 0..3 = dut, 4..7 = dut_p
        input [15:0] o;
        begin
            case (modelo)
                0: byte_de = m0.mem[o];  1: byte_de = m1.mem[o];
                2: byte_de = m2.mem[o];  3: byte_de = m3.mem[o];
`ifdef BENCH
                4: byte_de = p0.mem[o];  5: byte_de = p1.mem[o];
                6: byte_de = p2.mem[o];  default: byte_de = p3.mem[o];
`else
                4: byte_de = m0.mem[o];  5: byte_de = m1.mem[o];
                6: byte_de = m2.mem[o];  default: byte_de = m3.mem[o];
`endif
            endcase
        end
    endfunction

    task esperar_libre;
        integer espera;
        begin
            espera = 0;
            while ((wbusy || rbusy || wbusy_p || rbusy_p) && espera < 20000) begin
                @(negedge clk);  espera = espera + 1;
            end
            if (espera >= 20000) begin $display("ERROR: el controlador no termina"); errores = errores + 1; end
        end
    endtask

    task escribir;
        input [24:0] a;
        input [31:0] d;
        integer c, k;
        reg [15:0] o;
        begin
            @(negedge clk);  cs = 1;  wr = 1;  addr = a;  wdata = d;
            @(negedge clk);  cs = 0;  wr = 0;  addr = 0;  wdata = 0;
            esperar_libre;
            c = a[24:23];  o = {a[15:2], 2'b00};
            for (k = 0; k < 4; k = k + 1) begin            // byte de la dirección más baja = d[7:0]
                if (byte_de(c, o + k) !== d[8*k +: 8] || byte_de(c + 4, o + k) !== d[8*k +: 8]) begin
                    $display("ERROR: escritura %h en %h: byte %0d en la memoria = %h / %h (esperado %h)",
                             d, a, k, byte_de(c, o + k), byte_de(c + 4, o + k), d[8*k +: 8]);
                    errores = errores + 1;
                end
            end
        end
    endtask

    task leer;
        input [24:0] a;
        input [31:0] esperado;
        begin
            @(negedge clk);  cs = 1;  rd = 1;  addr = a;
            @(negedge clk);  cs = 0;  rd = 0;  addr = 0;
            esperar_libre;
            if (rdata !== esperado || rdata_p !== esperado) begin
                $display("ERROR: lectura en %h: rdata = %h / %h (esperado %h)", a, rdata, rdata_p, esperado);
                errores = errores + 1;
            end
        end
    endtask

    // direcciones de prueba: inicio, mitad y final de cada memoria
    reg  [24:0] dirs  [0:11];
    reg  [31:0] datos [0:11];
    integer     i, esc_por_memoria;

    initial begin
        $dumpfile("spiram_ctrl_TB.vcd");
        $dumpvars(0, spiram_ctrl_TB);
        clk = 0;  reset = 1;  cs = 0;  rd = 0;  wr = 0;  addr = 0;  wdata = 0;
        errores = 0;  n_pausas = 0;  n_pausas_p = 0;
        for (i = 0; i < 4; i = i + 1) begin
            dirs[3*i]     = {i[1:0], 23'h00_0000};
            dirs[3*i + 1] = {i[1:0], 23'h40_1234} & 25'h1FF_FFFC;
            dirs[3*i + 2] = {i[1:0], 23'h7F_FFFC};
            datos[3*i]     = 32'h1122_3344 + i;
            datos[3*i + 1] = 32'hDEAD_BEE0 + i;
            datos[3*i + 2] = 32'hC0FF_EE00 + (i << 4);
        end

        repeat (5) @(posedge clk);
        @(negedge clk) reset = 0;

        // 1) inicialización
        @(negedge clk);
        if (!(wbusy && rbusy)) begin $display("ERROR: no hay busy durante la inicializacion"); errores = errores + 1; end
        esperar_libre;
        if (m0.qpi !== 1'b1 || m1.qpi !== 1'b1 || m2.qpi !== 1'b1 || m3.qpi !== 1'b1) begin
            $display("ERROR: alguna memoria no quedo en QPI"); errores = errores + 1;
        end
        if (m0.n_resets != 1 || m1.n_resets != 1 || m2.n_resets != 1 || m3.n_resets != 1) begin
            $display("ERROR: cada memoria debe recibir un reset (0x66 + 0x99)"); errores = errores + 1;
        end
        $display("INFO: inicializacion terminada a los %0.1f us", $realtime / 1000.0);

        // 2) escrituras en las 4 memorias
        for (i = 0; i < 12; i = i + 1) escribir(dirs[i], datos[i]);
        // 3) lecturas
        for (i = 0; i < 12; i = i + 1) leer(dirs[i], datos[i]);
        // 4) sobrescribir y volver a leer una palabra
        escribir(dirs[4], 32'h0BAD_F00D);
        leer(dirs[4], 32'h0BAD_F00D);
        leer(dirs[5], datos[5]);

        // 5) cada palabra llegó solo a su memoria: 3 o 4 palabras (12 o 16 bytes) por memoria
        esc_por_memoria = 12;
        if (m0.n_escritos != 12 || m1.n_escritos != 16 || m2.n_escritos != 12 || m3.n_escritos != 12) begin
            $display("ERROR: bytes escritos por memoria = %0d %0d %0d %0d (esperado 12 16 12 12)",
                     m0.n_escritos, m1.n_escritos, m2.n_escritos, m3.n_escritos);
            errores = errores + 1;
        end

        // 6) tiempos: CE# en bajo menos de 4 us (tCEM conservador del diseño)
        if (m0.max_baja > 4000 || m1.max_baja > 4000 || m2.max_baja > 4000 || m3.max_baja > 4000) begin
            $display("ERROR: CE# en bajo mas de 4 us"); errores = errores + 1;
        end
        $display("INFO: CE# en bajo como maximo %0.1f ns", m1.max_baja);
        errores = errores + m0.errores + m1.errores + m2.errores + m3.errores + dec.errores;

`ifdef BENCH
        // 7) pausas: ninguna en el camino normal, una por transacción con T_CEM_LIM = 12
        if (n_pausas != 0) begin $display("ERROR: el dut hizo %0d pausas", n_pausas); errores = errores + 1; end
        if (n_pausas_p != 27) begin $display("ERROR: dut_p hizo %0d pausas (esperado 27)", n_pausas_p); errores = errores + 1; end
        $display("INFO: pausas de PAUSA_CEM: %0d (dut) y %0d (dut_p)", n_pausas, n_pausas_p);
        errores = errores + p0.errores + p1.errores + p2.errores + p3.errores + dec_p.errores;
`endif

        if (errores == 0) $display("PASS: spiram_ctrl inicializa las 4 memorias, escribe y lee en todas, con y sin PAUSA_CEM");
        else              $display("FAIL: spiram_ctrl, %0d errores", errores);
        $finish;
    end

    initial begin
        #5_000_000;
        $display("FAIL: spiram_ctrl, tiempo de simulacion agotado");
        $finish;
    end
endmodule
