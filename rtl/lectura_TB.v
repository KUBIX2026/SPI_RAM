`timescale 1ns/1ps
// =============================================================================
// lectura_TB.v · Testbench automático de lectura.v (B11 / E10_LECTURA)
// El testbench hace de ACCESO, PAUSA_CEM y SERIAL. Comprueba el orden de E10
// (ciclos de espera, PAUSA_CEM, recepción), los parámetros de cada llamada y
// que palabra = swap(sr) cuando llega done_lec.
// =============================================================================
module lectura_TB;
    localparam RX = 2'b01, DUMMY = 2'b10, D_CERO = 3'b000;

    reg         clk, reset, go_lec, done_pau, DONE;
    reg  [31:0] sr;
    wire        done_lec, go_pau, start;
    wire [31:0] palabra;
    wire [1:0]  dir;
    wire [2:0]  d_sel;
    wire [3:0]  ciclos;
    integer     errores, paso, cp, cs_, n_done;
    reg  [31:0] rx_valor;

    lectura dut (                        // N_DUMMY por defecto = 6
        .clk(clk), .reset(reset), .go_lec(go_lec), .done_lec(done_lec),
        .sr(sr), .palabra(palabra),
        .go_pau(go_pau), .done_pau(done_pau),
        .start(start), .dir(dir), .d_sel(d_sel), .ciclos(ciclos), .DONE(DONE)
    );

    always #18.519 clk = ~clk;

    // paso: 0 = espera DUMMY, 1 = espera go_pau, 2 = espera RX, 3 = espera done_lec
    always @(posedge clk) begin
        done_pau <= 0;  DONE <= 0;
        if (start) begin
            if (paso == 0) begin
                if (dir !== DUMMY || d_sel !== D_CERO || ciclos !== 4'd6) begin
                    $display("ERROR: primera llamada dir=%b d_sel=%b ciclos=%0d (esperado DUMMY, CERO, 6)", dir, d_sel, ciclos);
                    errores = errores + 1;
                end
                paso = 1;
            end else if (paso == 2) begin
                if (dir !== RX || d_sel !== D_CERO || ciclos !== 4'd8) begin
                    $display("ERROR: segunda llamada dir=%b d_sel=%b ciclos=%0d (esperado RX, CERO, 8)", dir, d_sel, ciclos);
                    errores = errores + 1;
                end
                paso = 3;
            end else begin
                $display("ERROR: llamada a SERIAL fuera de orden (paso %0d)", paso);
                errores = errores + 1;
            end
            cs_ <= 5;
        end else if (cs_ > 0) begin
            cs_ <= cs_ - 1;
            if (cs_ == 1) begin
                DONE <= 1;
                if (paso == 3) sr <= rx_valor;          // SERIAL deja lo recibido en sr
                else           sr <= 32'hXXXX_XXXX;
            end
        end
        if (go_pau) begin
            if (paso != 1) begin $display("ERROR: PAUSA_CEM fuera de orden"); errores = errores + 1; end
            paso = 2;  cp <= 3;
        end else if (cp > 0) begin cp <= cp - 1; if (cp == 1) done_pau <= 1; end
        if (done_lec) n_done = n_done + 1;
    end

    task probar;
        input [31:0] rx;
        input [31:0] esperado;
        integer espera;
        begin
            rx_valor = rx;  paso = 0;  n_done = 0;
            @(negedge clk) go_lec = 1;
            @(negedge clk) go_lec = 0;
            espera = 0;
            while (n_done == 0 && espera < 200) begin @(negedge clk); espera = espera + 1; end
            @(negedge clk);
            if (n_done != 1) begin $display("ERROR: done_lec dio %0d pulsos", n_done); errores = errores + 1; end
            if (palabra !== esperado) begin
                $display("ERROR: rx=%h -> palabra=%h (esperado %h)", rx, palabra, esperado);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("lectura_TB.vcd");
        $dumpvars(0, lectura_TB);
        clk = 0;  reset = 1;  go_lec = 0;  done_pau = 0;  DONE = 0;  sr = 0;
        errores = 0;  paso = 0;  cp = 0;  cs_ = 0;  n_done = 0;  rx_valor = 0;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        probar(32'h4433_2211, 32'h1122_3344);
        probar(32'hEFBE_ADDE, 32'hDEAD_BEEF);

        if (errores == 0) $display("PASS: lectura hace DUMMY, PAUSA_CEM y RX en orden y guarda palabra = swap(sr)");
        else              $display("FAIL: lectura, %0d errores", errores);
        $finish;
    end
endmodule
