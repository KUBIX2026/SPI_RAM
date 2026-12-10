`timescale 1ns/1ps
// =============================================================================
// vigilante_cem_TB.v · Testbench automático de vigilante_cem.v (B3 / E3)
// Comprueba que t_cem sube T_CEM_LIM + 2 ciclos después de bajar ce_n_o, que
// se mantiene hasta que ce_n_o sube, y que la cuenta se reinicia cada vez que
// CE# sube (aunque no se haya llegado al límite).
// =============================================================================
module vigilante_cem_TB;
    localparam T_CEM_LIM = 88;

    reg  clk, reset, ce_n_o;
    wire t_cem;
    integer errores, n;

    vigilante_cem dut (                  // T_CEM_LIM por defecto = 88
        .clk(clk), .reset(reset), .ce_n_o(ce_n_o), .t_cem(t_cem)
    );

    always #18.519 clk = ~clk;

    task medir;                          // baja CE# y cuenta ciclos hasta t_cem
        output integer ciclos;
        begin
            @(negedge clk) ce_n_o = 0;
            ciclos = 0;
            while (t_cem !== 1'b1 && ciclos < 500) begin
                @(negedge clk);  ciclos = ciclos + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("vigilante_cem_TB.vcd");
        $dumpvars(0, vigilante_cem_TB);
        clk = 0;  reset = 1;  ce_n_o = 1;  errores = 0;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        // 1) CE# en alto: nunca avisa
        repeat (150) @(negedge clk);
        if (t_cem !== 1'b0) begin $display("ERROR: t_cem con CE# en alto"); errores = errores + 1; end

        // 2) CE# bajo: avisa a los T_CEM_LIM + 2 ciclos
        medir(n);
        if (n != T_CEM_LIM + 2) begin
            $display("ERROR: t_cem a los %0d ciclos (esperado %0d)", n, T_CEM_LIM + 2);
            errores = errores + 1;
        end
        repeat (20) @(negedge clk);
        if (t_cem !== 1'b1) begin $display("ERROR: t_cem no se mantiene"); errores = errores + 1; end

        // 3) CE# sube: t_cem baja en el siguiente ciclo
        @(negedge clk) ce_n_o = 1;
        @(negedge clk);
        if (t_cem !== 1'b0) begin $display("ERROR: t_cem no baja al subir CE#"); errores = errores + 1; end

        // 4) CE# bajo 50 ciclos, sube y vuelve a bajar: la cuenta empieza de nuevo
        @(negedge clk) ce_n_o = 0;
        repeat (50) @(negedge clk);
        ce_n_o = 1;
        repeat (3) @(negedge clk);
        if (t_cem !== 1'b0) begin $display("ERROR: aviso falso"); errores = errores + 1; end
        medir(n);
        if (n != T_CEM_LIM + 2) begin
            $display("ERROR: la cuenta no se reinicio (%0d ciclos)", n);
            errores = errores + 1;
        end
        @(negedge clk) ce_n_o = 1;

        if (errores == 0) $display("PASS: vigilante_cem avisa a los T_CEM_LIM + 2 ciclos y se reinicia con CE# en alto");
        else              $display("FAIL: vigilante_cem, %0d errores", errores);
        $finish;
    end
endmodule
