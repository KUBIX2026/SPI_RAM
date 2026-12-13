`timescale 1ns/1ps
// =============================================================================
// espera_TB.v · Testbench automático de espera.v (B2 / E2_ESPERA)
// Para cada t_sel (PWR, DEC, GAP, CPH) da un pulso t_go y comprueba que
// T_DONE llega T + 1 ciclos después y dura un solo ciclo.
// =============================================================================
module espera_TB;
    localparam T_PWR = 4050, T_DEC = 2, T_GAP = 2, T_CPH = 2;

    reg        clk, reset, t_go;
    reg  [1:0] t_sel;
    wire       T_DONE;
    integer    errores;

    espera dut (                         // parámetros por defecto (los del diseño)
        .clk(clk), .reset(reset), .t_go(t_go), .t_sel(t_sel), .T_DONE(T_DONE)
    );

    always #18.519 clk = ~clk;

    task probar;
        input [1:0] sel;
        input integer T;
        integer n;
        begin
            @(negedge clk);  t_go = 1;  t_sel = sel;
            @(negedge clk);  t_go = 0;  t_sel = 2'b00;  // el llamador baja sus salidas
            n = 1;                                     // flancos desde el que tomó t_go
            while (T_DONE !== 1'b1 && n < T + 10) begin
                @(negedge clk);  n = n + 1;
            end
            if (n != T + 1) begin
                $display("ERROR: t_sel=%b, T=%0d: T_DONE a los %0d ciclos (esperado %0d)", sel, T, n, T + 1);
                errores = errores + 1;
            end
            @(negedge clk);
            if (T_DONE !== 1'b0) begin
                $display("ERROR: t_sel=%b: T_DONE dura mas de un ciclo", sel);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("espera_TB.vcd");
        $dumpvars(0, espera_TB);
        clk = 0;  reset = 1;  t_go = 0;  t_sel = 0;  errores = 0;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        probar(2'b01, T_DEC);
        probar(2'b10, T_GAP);
        probar(2'b11, T_CPH);
        probar(2'b00, T_PWR);
        probar(2'b01, T_DEC);           // otra vez, después de una espera larga

        if (errores == 0) $display("PASS: espera cumple T + 1 ciclos para PWR, DEC, GAP y CPH");
        else              $display("FAIL: espera, %0d errores", errores);
        $finish;
    end
endmodule
