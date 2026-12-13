`timescale 1ns/1ps
// =============================================================================
// serial_TB.v · Testbench automático de serial.v (B4 / E4_SERIAL)
// El testbench hace de RELOJ (pulsos sclk_tick cada 2 ciclos de clk mientras
// en = 1), de FSM que llama (start de un ciclo, luego baja sus parámetros) y
// de memoria (lee SIO en cada subida de SCLK y, en RX, saca nibbles en cada
// bajada). Comprueba:
//   - TX en SPI (1 bit/ciclo) y en QPI (4 bits/ciclo) con cada valor de d_sel;
//   - DUMMY (bus libre) y RX (el dato queda en sr);
//   - número de ciclos de SCLK = ciclos, SCLK termina en 0, DONE de un ciclo,
//     bus liberado al terminar, medio periodo de SCLK = 2 ciclos de clk.
// =============================================================================
module serial_TB;
    localparam TX = 2'b00, RX = 2'b01, DUMMY = 2'b10;
    localparam D_CERO = 3'b000, D_CMD = 3'b001, D_OP = 3'b010, D_A = 3'b011, D_PTX = 3'b100;

    reg         clk, reset, start, qpi;
    reg  [1:0]  dir;
    reg  [2:0]  d_sel;
    reg  [3:0]  ciclos;
    wire        DONE, en, sclk_o;
    wire [31:0] sr;
    wire [3:0]  sio_io;
    reg  [31:0] dato_cmd, dato_op, dato_a, dato_ptx;
    integer     errores;
    reg         run;                    // RELOJ simulado
    reg  [1:0]  dcnt;
    wire        sclk_tick;
    reg  [1:0]  dir_act;                // operación en curso

    serial dut (
        .clk(clk), .reset(reset),
        .start(start), .dir(dir), .d_sel(d_sel), .ciclos(ciclos), .DONE(DONE),
        .dato_cmd(dato_cmd), .dato_op(dato_op), .dato_a(dato_a), .dato_ptx(dato_ptx),
        .qpi(qpi), .en(en), .sclk_tick(sclk_tick),
        .sr(sr), .sclk_o(sclk_o), .sio_io(sio_io)
    );

    always #18.519 clk = ~clk;

    // ---------------------------------------- RELOJ simulado (DIV_H = 2)
    assign sclk_tick = run & (dcnt == 2'd1);
    always @(posedge clk) begin
        run  <= en;
        dcnt <= (!run || dcnt == 2'd1) ? 2'd0 : dcnt + 2'd1;
    end

    // ---------------------------------------- memoria simulada
    reg  [31:0] capt;                   // lo que la "memoria" leyó en SIO
    integer     nflancos, n_done, t_ult, min_medio, ciclo;
    reg         tb_oe;
    reg  [3:0]  tb_nib;
    reg  [31:0] tb_palabra;
    integer     tb_idx;
    assign sio_io = tb_oe ? tb_nib : 4'bzzzz;

    always @(posedge clk) begin
        ciclo = ciclo + 1;
        if (DONE) n_done = n_done + 1;
    end

    always @(sclk_o) begin              // medio periodo mínimo de SCLK
        if (t_ult >= 0 && (ciclo - t_ult) < min_medio) min_medio = ciclo - t_ult;
        t_ult = ciclo;
    end

    always @(posedge sclk_o) begin
        nflancos = nflancos + 1;
        if (qpi) begin
            capt = {capt[27:0], sio_io};
            if (^sio_io === 1'bx && !tb_oe && dir_act == TX) begin
                $display("ERROR: SIO sin manejar en una subida de SCLK (QPI)");
                errores = errores + 1;
            end
        end else begin
            capt = {capt[30:0], sio_io[0]};
            if (dir_act == TX && sio_io[3:1] !== 3'bzzz) begin
                $display("ERROR: en SPI solo debe manejarse SIO0");
                errores = errores + 1;
            end
        end
    end

    always @(negedge sclk_o) begin      // la memoria saca el siguiente nibble
        if (tb_oe && dir_act == RX) begin
            tb_idx = tb_idx + 1;
            tb_nib <= #2 tb_palabra[31 - 4*tb_idx -: 4];
        end
    end

    // ---------------------------------------- FSM que llama
    task llamar;
        input [1:0]  d;
        input [2:0]  ds;
        input [3:0]  c;
        input [31:0] esperado;          // lo que debe ver la memoria (TX) o quedar en sr (RX)
        input integer bits;             // bits que compara
        reg   [31:0] mascara;
        integer      espera;
        begin
            capt = 0;  nflancos = 0;  n_done = 0;  dir_act = d;
            @(negedge clk);  start = 1;  dir = d;  d_sel = ds;  ciclos = c;
            @(negedge clk);  start = 0;  dir = 0;  d_sel = 0;  ciclos = 0;   // el llamador baja sus parámetros
            espera = 0;
            while (n_done == 0 && espera < 400) begin @(negedge clk); espera = espera + 1; end
            @(negedge clk);
            mascara = (bits == 32) ? 32'hFFFF_FFFF : ((32'd1 << bits) - 1);
            if (n_done != 1) begin
                $display("ERROR: dir=%b d_sel=%b: DONE dio %0d pulsos", d, ds, n_done);
                errores = errores + 1;
            end
            if (nflancos != c) begin
                $display("ERROR: dir=%b d_sel=%b: %0d ciclos de SCLK (esperado %0d)", d, ds, nflancos, c);
                errores = errores + 1;
            end
            if (sclk_o !== 1'b0) begin
                $display("ERROR: SCLK no termina en 0");
                errores = errores + 1;
            end
            if (d == TX && (capt & mascara) !== (esperado & mascara)) begin
                $display("ERROR: TX d_sel=%b qpi=%b: la memoria leyo %h (esperado %h)", ds, qpi, capt & mascara, esperado & mascara);
                errores = errores + 1;
            end
            if (d == RX && sr !== esperado) begin
                $display("ERROR: RX: sr = %h (esperado %h)", sr, esperado);
                errores = errores + 1;
            end
            if (!tb_oe && sio_io !== 4'bzzzz) begin
                $display("ERROR: el bus no quedo libre al terminar (sio_io = %b)", sio_io);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("serial_TB.vcd");
        $dumpvars(0, serial_TB);
        clk = 0;  reset = 1;  start = 0;  dir = 0;  d_sel = 0;  ciclos = 0;  qpi = 0;
        errores = 0;  ciclo = 0;  t_ult = -1;  min_medio = 1000;  tb_oe = 0;  tb_nib = 0;
        tb_idx = 0;  tb_palabra = 0;  dir_act = TX;  capt = 0;  nflancos = 0;  n_done = 0;
        run = 0;  dcnt = 0;
        dato_cmd = {8'h99, 24'h000000};
        dato_op  = {8'hEB, 24'h000000};
        dato_a   = {24'h3A5C78, 8'h00};
        dato_ptx = 32'hDEADBEEF;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        // SPI: comando de 8 bits por SIO0
        qpi = 0;
        llamar(TX, D_CMD, 4'd8, 32'h0000_0099, 8);
        // QPI: opcode, dirección y palabra
        qpi = 1;
        llamar(TX, D_OP,  4'd2, 32'h0000_00EB, 8);
        llamar(TX, D_A,   4'd6, 32'h003A_5C78, 24);
        llamar(TX, D_PTX, 4'd8, 32'hDEAD_BEEF, 32);
        // ciclos de espera: bus libre
        llamar(DUMMY, D_CERO, 4'd6, 32'h0, 0);
        // RX: la "memoria" saca 0xCAFEBABE, un nibble por bajada de SCLK
        tb_palabra = 32'hCAFE_BABE;  tb_idx = 0;  tb_nib = 4'hC;  tb_oe = 1;
        llamar(RX, D_CERO, 4'd8, 32'hCAFE_BABE, 32);
        tb_oe = 0;

        if (min_medio != 2) begin
            $display("ERROR: medio periodo minimo de SCLK = %0d ciclos (esperado 2)", min_medio);
            errores = errores + 1;
        end

        if (errores == 0) $display("PASS: serial transmite en SPI y QPI, respeta ciclos, libera el bus y recibe en sr");
        else              $display("FAIL: serial, %0d errores", errores);
        $finish;
    end
endmodule
