`timescale 1ns/1ps
// =============================================================================
// escritura_TB.v · Testbench automático de escritura.v (B10 / E9_ESCRITURA)
// El testbench hace de ACCESO, PAUSA_CEM y SERIAL. Comprueba el orden de E9
// (primero PAUSA_CEM, luego SERIAL(TX, palabra_tx, 8)), el reordenamiento de
// bytes de palabra_tx y el pulso done_esc.
// =============================================================================
module escritura_TB;
    localparam TX = 2'b00, D_PTX = 3'b100;

    reg         clk, reset, go_esc, done_pau, DONE;
    reg  [31:0] wdata_r;
    wire        done_esc, go_pau, start;
    wire [31:0] dato_ptx;
    wire [1:0]  dir;
    wire [2:0]  d_sel;
    wire [3:0]  ciclos;
    integer     errores, paso, cp, cs_, n_done;

    escritura dut (
        .clk(clk), .reset(reset), .go_esc(go_esc), .done_esc(done_esc),
        .wdata_r(wdata_r), .dato_ptx(dato_ptx),
        .go_pau(go_pau), .done_pau(done_pau),
        .start(start), .dir(dir), .d_sel(d_sel), .ciclos(ciclos), .DONE(DONE)
    );

    always #18.519 clk = ~clk;

    // paso: 0 = esperando go_pau, 1 = esperando start, 2 = esperando done_esc
    always @(posedge clk) begin
        done_pau <= 0;  DONE <= 0;
        if (go_pau) begin
            if (paso != 0) begin $display("ERROR: go_pau fuera de orden"); errores = errores + 1; end
            paso = 1;  cp <= 3;
        end else if (cp > 0) begin cp <= cp - 1; if (cp == 1) done_pau <= 1; end
        if (start) begin
            if (paso != 1) begin $display("ERROR: SERIAL antes de terminar PAUSA_CEM"); errores = errores + 1; end
            if (dir !== TX || d_sel !== D_PTX || ciclos !== 4'd8) begin
                $display("ERROR: parametros de SERIAL dir=%b d_sel=%b ciclos=%0d", dir, d_sel, ciclos);
                errores = errores + 1;
            end
            paso = 2;  cs_ <= 5;
        end else if (cs_ > 0) begin cs_ <= cs_ - 1; if (cs_ == 1) DONE <= 1; end
        if (done_esc) begin
            if (paso != 2) begin $display("ERROR: done_esc antes de SERIAL"); errores = errores + 1; end
            n_done = n_done + 1;
        end
    end

    task probar;
        input [31:0] w;
        input [31:0] esperado;
        integer espera;
        begin
            wdata_r = w;  paso = 0;  n_done = 0;
            #1;
            if (dato_ptx !== esperado) begin
                $display("ERROR: wdata_r=%h -> palabra_tx=%h (esperado %h)", w, dato_ptx, esperado);
                errores = errores + 1;
            end
            @(negedge clk) go_esc = 1;
            @(negedge clk) go_esc = 0;
            espera = 0;
            while (n_done == 0 && espera < 100) begin @(negedge clk); espera = espera + 1; end
            @(negedge clk);
            if (n_done != 1) begin $display("ERROR: done_esc dio %0d pulsos", n_done); errores = errores + 1; end
        end
    endtask

    initial begin
        $dumpfile("escritura_TB.vcd");
        $dumpvars(0, escritura_TB);
        clk = 0;  reset = 1;  go_esc = 0;  done_pau = 0;  DONE = 0;  wdata_r = 0;
        errores = 0;  paso = 0;  cp = 0;  cs_ = 0;  n_done = 0;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        probar(32'h1122_3344, 32'h4433_2211);
        probar(32'hDEAD_BEEF, 32'hEFBE_ADDE);

        if (errores == 0) $display("PASS: escritura llama a PAUSA_CEM, envia palabra_tx con los bytes invertidos y retorna");
        else              $display("FAIL: escritura, %0d errores", errores);
        $finish;
    end
endmodule
