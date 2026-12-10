`timescale 1ns/1ps
// =============================================================================
// reloj_TB.v · Testbench automático de reloj.v (B1 / E1_RELOJ)
// Comprueba, con DIV_H = 1 (valor del diseño) y DIV_H = 3:
//   - sin en no hay pulsos sclk_tick;
//   - con en = 1 hay un pulso cada DIV_H ciclos de clk;
//   - al bajar en, los pulsos se detienen.
// =============================================================================
module reloj_TB;
    reg  clk, reset, en;
    wire tick1, tick3;
    integer errores, ciclo, n1, n3, ult1, ult3;

    reloj dut (.clk(clk), .reset(reset), .en(en), .sclk_tick(tick1));       // DIV_H = 1 (diseño)
`ifdef BENCH
    // Solo en la simulación RTL (make sim): la netlist sintetizada no tiene
    // parámetros, así que la copia con DIV_H = 3 no existe en make sim_post_syn.
    reloj #(.DIV_H(3)) dut3 (.clk(clk), .reset(reset), .en(en), .sclk_tick(tick3));
`else
    assign tick3 = 1'b0;
`endif

    always #18.519 clk = ~clk;          // 27 MHz

    // Monitor: intervalo entre pulsos mientras en = 1
    always @(posedge clk) begin
        ciclo = ciclo + 1;
        if (tick1) begin
            if (ult1 >= 0 && (ciclo - ult1) != 1) begin
                $display("ERROR: DIV_H=1, pulsos separados %0d ciclos", ciclo - ult1);
                errores = errores + 1;
            end
            ult1 = ciclo;  n1 = n1 + 1;
        end
        if (tick3) begin
            if (ult3 >= 0 && (ciclo - ult3) != 3) begin
                $display("ERROR: DIV_H=3, pulsos separados %0d ciclos", ciclo - ult3);
                errores = errores + 1;
            end
            ult3 = ciclo;  n3 = n3 + 1;
        end
    end

    initial begin
        $dumpfile("reloj_TB.vcd");
        $dumpvars(0, reloj_TB);
        clk = 0;  reset = 1;  en = 0;  errores = 0;  ciclo = 0;
        n1 = 0;  n3 = 0;  ult1 = -1;  ult3 = -1;

        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        // 1) detenido: sin pulsos
        repeat (10) @(posedge clk);
        if (n1 != 0 || n3 != 0) begin
            $display("ERROR: hay pulsos con en = 0");
            errores = errores + 1;
        end

        // 2) en = 1 durante 30 ciclos
        @(negedge clk) en = 1;
        repeat (30) @(posedge clk);
        @(negedge clk) en = 0;
        // DIV_H = 1: el primer pulso llega un ciclo después de en (R_RUN)
        if (n1 < 28 || n1 > 30) begin
            $display("ERROR: DIV_H=1 dio %0d pulsos en 30 ciclos", n1);
            errores = errores + 1;
        end
`ifdef BENCH
        if (n3 < 9 || n3 > 10) begin
            $display("ERROR: DIV_H=3 dio %0d pulsos en 30 ciclos", n3);
            errores = errores + 1;
        end
`endif

        // 3) al bajar en se detiene (como máximo un pulso más)
        n1 = 0;  n3 = 0;  ult1 = -1;  ult3 = -1;
        repeat (12) @(posedge clk);
        if (n1 > 1 || n3 > 1) begin
            $display("ERROR: siguen los pulsos con en = 0 (%0d, %0d)", n1, n3);
            errores = errores + 1;
        end

        if (errores == 0) $display("PASS: reloj genera sclk_tick cada DIV_H ciclos solo con en = 1");
        else              $display("FAIL: reloj, %0d errores", errores);
        $finish;
    end
endmodule
