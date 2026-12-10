`timescale 1ns/1ps
// =============================================================================
// direccionamiento_TB.v · Testbench automático de direccionamiento.v
// (B9 / E8_DIRECCIONAMIENTO)
// El testbench hace de quien llama y de SERIAL. Comprueba que cada llamada
// produce un solo SERIAL(TX, {A, 8'b0}, 6), con A = {1'b0, addr_r[22:2], 2'b00},
// y que done_dir llega un ciclo después del DONE de SERIAL.
// =============================================================================
module direccionamiento_TB;
    localparam TX = 2'b00, D_A = 3'b011;

    reg         clk, reset, go_dir, DONE;
    reg  [24:0] addr_r;
    wire        done_dir, start;
    wire [31:0] dato_a;
    wire [1:0]  dir;
    wire [2:0]  d_sel;
    wire [3:0]  ciclos;
    integer     errores, n_start, cs_, ciclo, ciclo_done, ciclo_fin;

    direccionamiento dut (
        .clk(clk), .reset(reset), .go_dir(go_dir), .done_dir(done_dir),
        .addr_r(addr_r), .dato_a(dato_a),
        .start(start), .dir(dir), .d_sel(d_sel), .ciclos(ciclos), .DONE(DONE)
    );

    always #18.519 clk = ~clk;

    always @(posedge clk) begin          // SERIAL simulado
        ciclo = ciclo + 1;
        DONE <= 0;
        if (start) begin
            n_start = n_start + 1;
            if (dir !== TX || d_sel !== D_A || ciclos !== 4'd6) begin
                $display("ERROR: parametros de SERIAL dir=%b d_sel=%b ciclos=%0d", dir, d_sel, ciclos);
                errores = errores + 1;
            end
            cs_ <= 6;
        end else if (cs_ > 0) begin
            cs_ <= cs_ - 1;
            if (cs_ == 1) begin DONE <= 1; ciclo_done = ciclo + 1; end
        end
        if (done_dir) ciclo_fin = ciclo;
    end

    task probar;
        input [24:0] a;
        reg   [31:0] esperado;
        integer espera;
        begin
            addr_r = a;  n_start = 0;  ciclo_fin = -1;
            esperado = {1'b0, a[22:2], 2'b00, 8'h00};
            #1;
            if (dato_a !== esperado) begin
                $display("ERROR: addr_r=%h -> dato_a=%h (esperado %h)", a, dato_a, esperado);
                errores = errores + 1;
            end
            @(negedge clk) go_dir = 1;
            @(negedge clk) go_dir = 0;
            espera = 0;
            while (ciclo_fin < 0 && espera < 100) begin @(negedge clk); espera = espera + 1; end
            if (n_start != 1) begin $display("ERROR: %0d llamadas a SERIAL", n_start); errores = errores + 1; end
            if (ciclo_fin != ciclo_done + 1) begin
                $display("ERROR: done_dir no llega un ciclo despues de DONE");
                errores = errores + 1;
            end
            repeat (2) @(negedge clk);
        end
    endtask

    initial begin
        $dumpfile("direccionamiento_TB.vcd");
        $dumpvars(0, direccionamiento_TB);
        clk = 0;  reset = 1;  go_dir = 0;  DONE = 0;  addr_r = 0;
        errores = 0;  n_start = 0;  cs_ = 0;  ciclo = 0;  ciclo_done = 0;  ciclo_fin = -1;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        probar(25'h000_0000);
        probar(25'h07F_FFFC);           // último word de la memoria 0
        probar(25'h0AB_CDEF);           // bits [1:0] se ignoran
        probar(25'h1FF_FFFF);

        if (errores == 0) $display("PASS: direccionamiento envia {0, addr_r[22:2], 00} en 6 ciclos y retorna");
        else              $display("FAIL: direccionamiento, %0d errores", errores);
        $finish;
    end
endmodule
