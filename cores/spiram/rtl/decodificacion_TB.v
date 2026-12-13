`timescale 1ns/1ps
// =============================================================================
// decodificacion_TB.v · Testbench automático de decodificacion.v (B8)
// Comprueba sel = addr_r[24:23] en los bordes de cada memoria y con
// direcciones pseudoaleatorias.
// =============================================================================
module decodificacion_TB;
    reg  [24:0] addr_r;
    wire [1:0]  sel;
    integer     errores, i;

    decodificacion dut (.addr_r(addr_r), .sel(sel));

    task probar;
        input [24:0] a;
        input [1:0]  esperado;
        begin
            addr_r = a;  #10;
            if (sel !== esperado) begin
                $display("ERROR: addr_r=%h -> sel=%b (esperado %b)", a, sel, esperado);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("decodificacion_TB.vcd");
        $dumpvars(0, decodificacion_TB);
        errores = 0;
        // inicio y fin de cada memoria de 8 MB
        probar(25'h000_0000, 2'd0);  probar(25'h07F_FFFC, 2'd0);
        probar(25'h080_0000, 2'd1);  probar(25'h0FF_FFFC, 2'd1);
        probar(25'h100_0000, 2'd2);  probar(25'h17F_FFFC, 2'd2);
        probar(25'h180_0000, 2'd3);  probar(25'h1FF_FFFC, 2'd3);
        // pseudoaleatorias
        for (i = 0; i < 200; i = i + 1) begin
            addr_r = $random;  #10;
            if (sel !== addr_r[24:23]) begin
                $display("ERROR: addr_r=%h -> sel=%b", addr_r, sel);
                errores = errores + 1;
            end
        end
        if (errores == 0) $display("PASS: decodificacion elige la memoria con addr_r[24:23]");
        else              $display("FAIL: decodificacion, %0d errores", errores);
        $finish;
    end
endmodule
