`timescale 1ns/1ps
// =============================================================================
// perip_spiram_TB.v · Testbench automático del periférico completo (CSR)
// El testbench hace de CPU sobre el bus CSR, con la misma temporización que la
// FemtoRV32 del SoC: en un lw, cs y rd duran un ciclo y la CPU toma d_out en
// el ciclo siguiente (cs sigue activo); en un sw, cs y wr duran un ciclo.
// Del lado de los pines están el SN74HCS138 y las cuatro APS6404L.
// Comprueba, como lo haría el firmware:
//   - STATUS.BUSY = 1 durante la inicialización y una orden dada en ese
//     momento se ignora;
//   - lectura de ADDR y WDATA;
//   - escritura y lectura de palabras en las 4 memorias por ADDR, WDATA,
//     CTRL, STATUS y RDATA; BUSY = 1 justo después de dar la orden;
//   - órdenes seguidas sin pausa entre ellas.
// =============================================================================
module perip_spiram_TB;
    localparam ADDR_ADDR = 5'h00, ADDR_WDATA = 5'h04, ADDR_CTRL = 5'h08,
               ADDR_RDATA = 5'h0C, ADDR_STATUS = 5'h10;
    localparam CMD_LEER = 32'h1, CMD_ESCRIBIR = 32'h2;

    reg         clk, rst, cs, rd, wr;
    reg  [4:0]  addr;
    reg  [31:0] d_in;
    wire [31:0] d_out;
    wire        sclk_o, ce_n_o;
    wire [1:0]  sel_o;
    wire [3:0]  sio;
    wire [7:0]  y_n;
    integer     errores;

    perip_spiram dut (
        .clk(clk), .rst(rst), .d_in(d_in), .cs(cs), .addr(addr), .rd(rd), .wr(wr),
        .d_out(d_out), .sclk_o(sclk_o), .sio_io(sio), .ce_n_o(ce_n_o), .sel_o(sel_o)
    );
    sn74hcs138_modelo dec (.a0(sel_o[0]), .a1(sel_o[1]), .a2(1'b0),
                           .g1(1'b1), .g2a_n(ce_n_o), .g2b_n(1'b0), .y_n(y_n));
    aps6404l_modelo #(.ID(0)) m0 (.ce_n(y_n[0]), .sclk(sclk_o), .sio(sio));
    aps6404l_modelo #(.ID(1)) m1 (.ce_n(y_n[1]), .sclk(sclk_o), .sio(sio));
    aps6404l_modelo #(.ID(2)) m2 (.ce_n(y_n[2]), .sclk(sclk_o), .sio(sio));
    aps6404l_modelo #(.ID(3)) m3 (.ce_n(y_n[3]), .sclk(sclk_o), .sio(sio));
    pullup (sio[0]);  pullup (sio[1]);  pullup (sio[2]);  pullup (sio[3]);

    always #18.519 clk = ~clk;

    // ------------------------------------------------------- accesos CSR
    task csr_escribir;                   // sw
        input [4:0]  a;
        input [31:0] d;
        begin
            @(negedge clk);  cs = 1;  wr = 1;  addr = a;  d_in = d;
            @(negedge clk);  cs = 0;  wr = 0;  addr = 0;  d_in = 0;
        end
    endtask

    task csr_leer;                       // lw: rd un ciclo, dato en el siguiente
        input  [4:0]  a;
        output [31:0] d;
        begin
            @(negedge clk);  cs = 1;  rd = 1;  addr = a;
            @(negedge clk);  rd = 0;  d = d_out;
            @(negedge clk);  cs = 0;  addr = 0;
        end
    endtask

    // ------------------------------------------------------- "driver" en Verilog
    reg [31:0] st, dato;
    integer    vueltas;

    task esperar_libre;                  // while (STATUS & BUSY);
        begin
            vueltas = 0;
            csr_leer(ADDR_STATUS, st);
            while (st[0] && vueltas < 20000) begin
                csr_leer(ADDR_STATUS, st);
                vueltas = vueltas + 1;
            end
            if (vueltas >= 20000) begin $display("ERROR: BUSY no baja"); errores = errores + 1; end
        end
    endtask

    task ram_escribir;
        input [24:0] a;
        input [31:0] d;
        begin
            esperar_libre;
            csr_escribir(ADDR_ADDR, {7'd0, a});
            csr_escribir(ADDR_WDATA, d);
            csr_escribir(ADDR_CTRL, CMD_ESCRIBIR);
            csr_leer(ADDR_STATUS, st);
            if (st[0] !== 1'b1) begin $display("ERROR: BUSY = 0 justo despues de la orden de escritura"); errores = errores + 1; end
            esperar_libre;
        end
    endtask

    task ram_leer;
        input  [24:0] a;
        output [31:0] d;
        begin
            esperar_libre;
            csr_escribir(ADDR_ADDR, {7'd0, a});
            csr_escribir(ADDR_CTRL, CMD_LEER);
            csr_leer(ADDR_STATUS, st);
            if (st[0] !== 1'b1) begin $display("ERROR: BUSY = 0 justo despues de la orden de lectura"); errores = errores + 1; end
            esperar_libre;
            csr_leer(ADDR_RDATA, d);
        end
    endtask

    reg  [24:0] dirs  [0:7];
    reg  [31:0] datos [0:7];
    integer     i;

    initial begin
        $dumpfile("perip_spiram_TB.vcd");
        $dumpvars(0, perip_spiram_TB);
        clk = 0;  rst = 1;  cs = 0;  rd = 0;  wr = 0;  addr = 0;  d_in = 0;  errores = 0;
        for (i = 0; i < 4; i = i + 1) begin
            dirs[2*i]      = {i[1:0], 23'h00_0010};
            dirs[2*i + 1]  = {i[1:0], 23'h7F_FFF0};
            datos[2*i]     = 32'hA000_0000 | (i << 16) | 32'h1234;
            datos[2*i + 1] = 32'h5000_0000 | (i << 16) | 32'hABCD;
        end
        repeat (5) @(posedge clk);
        @(negedge clk) rst = 0;

        // 1) durante la inicialización: BUSY = 1 y las órdenes se ignoran
        csr_leer(ADDR_STATUS, st);
        if (st[0] !== 1'b1) begin $display("ERROR: BUSY = 0 durante la inicializacion"); errores = errores + 1; end
        csr_escribir(ADDR_ADDR, 32'h0000_0100);
        csr_escribir(ADDR_WDATA, 32'hFFFF_FFFF);
        csr_escribir(ADDR_CTRL, CMD_ESCRIBIR);
        esperar_libre;
        $display("INFO: inicializacion terminada a los %0.1f us", $realtime / 1000.0);
        repeat (20) @(negedge clk);
        if (m0.n_escritos != 0) begin $display("ERROR: se ejecuto una orden dada durante la inicializacion"); errores = errores + 1; end

        // 2) los registros de escritura se leen de vuelta
        csr_escribir(ADDR_ADDR, 32'hFFFF_FFFF);
        csr_leer(ADDR_ADDR, dato);
        if (dato !== 32'h01FF_FFFF) begin $display("ERROR: ADDR = %h", dato); errores = errores + 1; end
        csr_escribir(ADDR_WDATA, 32'h8765_4321);
        csr_leer(ADDR_WDATA, dato);
        if (dato !== 32'h8765_4321) begin $display("ERROR: WDATA = %h", dato); errores = errores + 1; end

        // 3) escribir y leer en las 4 memorias
        for (i = 0; i < 8; i = i + 1) ram_escribir(dirs[i], datos[i]);
        for (i = 0; i < 8; i = i + 1) begin
            ram_leer(dirs[i], dato);
            if (dato !== datos[i]) begin
                $display("ERROR: RAM[%h] = %h (esperado %h)", dirs[i], dato, datos[i]);
                errores = errores + 1;
            end
        end

        // 4) orden de bytes dentro de la memoria (little-endian)
        if (m2.mem[16'h0010] !== 8'h34 || m2.mem[16'h0011] !== 8'h12 ||
            m2.mem[16'h0012] !== 8'h02 || m2.mem[16'h0013] !== 8'hA0) begin
            $display("ERROR: orden de bytes en la memoria 2: %h %h %h %h",
                     m2.mem[16'h0010], m2.mem[16'h0011], m2.mem[16'h0012], m2.mem[16'h0013]);
            errores = errores + 1;
        end

        errores = errores + m0.errores + m1.errores + m2.errores + m3.errores + dec.errores;

        if (errores == 0) $display("PASS: perip_spiram escribe y lee las 4 memorias por CSR (ADDR, WDATA, CTRL, STATUS, RDATA)");
        else              $display("FAIL: perip_spiram, %0d errores", errores);
        $finish;
    end

    initial begin
        #5_000_000;
        $display("FAIL: perip_spiram, tiempo de simulacion agotado");
        $finish;
    end
endmodule
