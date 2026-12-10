`timescale 1ns/1ps
// =============================================================================
// acceso_TB.v · Testbench automático de acceso.v (B7 / E7_ACCESO)
// El testbench hace de CPU (pulsos rd / wr de un ciclo), de INICIALIZACIÓN
// (busy_i e init_done) y de ESPERA, SERIAL, DIRECCIONAMIENTO, ESCRITURA y
// LECTURA. Comprueba:
//   - mientras busy_i = 1 o ACCESO sigue en A_INIT, wbusy = rbusy = 1;
//   - captura de la petición (addr_r, wdata_r, we_r) en el ciclo de cs;
//   - wbusy / rbusy suben en el mismo ciclo de la petición y bajan al volver
//     a A_IDLE;
//   - secuencia de E7 en escritura y en lectura: sel_o = sel, ACTIVAR_CHIP(),
//     opcode (0x38 o 0xEB), DIRECCIONAMIENTO, ESCRITURA o LECTURA,
//     LIBERAR_CHIP(T_CPH);
//   - rdata = palabra al terminar una lectura.
// =============================================================================
module acceso_TB;
    localparam TX = 2'b00, D_OP = 3'b010;
    localparam SEL_DEC = 2'b01, SEL_CPH = 2'b11;
    localparam EV_CEOFF = 16'h1000, EV_CEON = 16'h2000, EV_TGO = 16'h3000,
               EV_START = 16'h4000, EV_GODIR = 16'h5000, EV_SEL = 16'h7000,
               EV_GOESC = 16'hC000, EV_GOLEC = 16'hD000;

    reg         clk, reset, cs, rd, wr, init_done, busy_i;
    reg  [24:0] addr;
    reg  [31:0] wdata, palabra;
    reg         T_DONE, DONE, done_dir, done_esc, done_lec;
    wire [31:0] rdata, wdata_r, dato_op;
    wire [24:0] addr_r;
    wire        wbusy, rbusy, we_r, sel_ld_dec, ce_on, ce_off, t_go, start, go_dir, go_esc, go_lec;
    wire [1:0]  t_sel, dir, sel;
    wire [2:0]  d_sel;
    wire [3:0]  ciclos;
    integer     errores;

    acceso dut (
        .clk(clk), .reset(reset),
        .cs(cs), .rd(rd), .wr(wr), .addr(addr), .wdata(wdata),
        .rdata(rdata), .wbusy(wbusy), .rbusy(rbusy),
        .init_done(init_done), .busy_i(busy_i),
        .addr_r(addr_r), .wdata_r(wdata_r), .we_r(we_r), .dato_op(dato_op),
        .sel_ld_dec(sel_ld_dec), .ce_on(ce_on), .ce_off(ce_off),
        .t_go(t_go), .t_sel(t_sel), .T_DONE(T_DONE),
        .start(start), .dir(dir), .d_sel(d_sel), .ciclos(ciclos), .DONE(DONE),
        .go_dir(go_dir), .done_dir(done_dir),
        .go_esc(go_esc), .done_esc(done_esc),
        .go_lec(go_lec), .done_lec(done_lec),
        .palabra(palabra)
    );

    // memoria elegida por DECODIFICACIÓN (sel = addr_r[24:23]), para el registro
    assign sel = addr_r[24:23];

    always #18.519 clk = ~clk;

    // ------------------------------------- métodos y funciones simulados
    integer ce, cs_, cd, cw, cl;
    always @(posedge clk) begin
        T_DONE <= 0;  DONE <= 0;  done_dir <= 0;  done_esc <= 0;  done_lec <= 0;
        if (t_go)   ce  <= 3; else if (ce  > 0) begin ce  <= ce  - 1; if (ce  == 1) T_DONE   <= 1; end
        if (start)  cs_ <= 4; else if (cs_ > 0) begin cs_ <= cs_ - 1; if (cs_ == 1) DONE     <= 1; end
        if (go_dir) cd  <= 3; else if (cd  > 0) begin cd  <= cd  - 1; if (cd  == 1) done_dir <= 1; end
        if (go_esc) cw  <= 5; else if (cw  > 0) begin cw  <= cw  - 1; if (cw  == 1) done_esc <= 1; end
        if (go_lec) cl  <= 5; else if (cl  > 0) begin cl  <= cl  - 1; if (cl  == 1) done_lec <= 1; end
    end

    // ------------------------------------- registro de órdenes
    reg [15:0] reg_ev [0:63];
    reg [15:0] esp_ev [0:63];
    integer    n_ev, n_esp;
    always @(posedge clk) begin
        if (!reset) begin
            if (sel_ld_dec) begin reg_ev[n_ev] = EV_SEL | sel;                                          n_ev = n_ev + 1; end
            if (ce_on)      begin reg_ev[n_ev] = EV_CEON;                                               n_ev = n_ev + 1; end
            if (ce_off)     begin reg_ev[n_ev] = EV_CEOFF;                                              n_ev = n_ev + 1; end
            if (t_go)       begin reg_ev[n_ev] = EV_TGO | t_sel;                                        n_ev = n_ev + 1; end
            if (start)      begin reg_ev[n_ev] = EV_START | {dato_op[31:24], dir == TX && d_sel == D_OP, ciclos == 4'd2};
                                  n_ev = n_ev + 1; end
            if (go_dir)     begin reg_ev[n_ev] = EV_GODIR;                                              n_ev = n_ev + 1; end
            if (go_esc)     begin reg_ev[n_ev] = EV_GOESC;                                              n_ev = n_ev + 1; end
            if (go_lec)     begin reg_ev[n_ev] = EV_GOLEC;                                              n_ev = n_ev + 1; end
        end
    end

    task esp;  input [15:0] c_;  begin esp_ev[n_esp] = c_;  n_esp = n_esp + 1;  end  endtask

    task revisar_ordenes;
        input [8*16-1:0] nombre;
        integer i;
        begin
            if (n_ev != n_esp) begin
                $display("ERROR (%0s): %0d ordenes (esperadas %0d)", nombre, n_ev, n_esp);
                errores = errores + 1;
            end
            for (i = 0; i < n_esp && i < n_ev; i = i + 1)
                if (reg_ev[i] !== esp_ev[i]) begin
                    $display("ERROR (%0s): orden %0d = %h (esperada %h)", nombre, i, reg_ev[i], esp_ev[i]);
                    errores = errores + 1;
                end
        end
    endtask

    // ------------------------------------- CPU
    task peticion;                       // pulso de un ciclo y espera a que baje busy
        input        es_esc;
        input [24:0] a;
        input [31:0] d;
        integer espera;
        begin
            n_ev = 0;
            @(negedge clk);  cs = 1;  addr = a;  wdata = d;  wr = es_esc;  rd = !es_esc;
            #1;
            if (es_esc && (wbusy !== 1'b1 || rbusy !== 1'b0)) begin
                $display("ERROR: wbusy/rbusy no responden en el ciclo de la peticion de escritura");
                errores = errores + 1;
            end
            if (!es_esc && (rbusy !== 1'b1 || wbusy !== 1'b0)) begin
                $display("ERROR: wbusy/rbusy no responden en el ciclo de la peticion de lectura");
                errores = errores + 1;
            end
            @(negedge clk);  cs = 0;  wr = 0;  rd = 0;  addr = 25'h1FFFFFF;  wdata = 32'h0;
            if (addr_r !== a || we_r !== es_esc || (es_esc && wdata_r !== d)) begin
                $display("ERROR: captura incorrecta (addr_r=%h we_r=%b wdata_r=%h)", addr_r, we_r, wdata_r);
                errores = errores + 1;
            end
            espera = 0;
            while ((wbusy || rbusy) && espera < 300) begin @(negedge clk); espera = espera + 1; end
            if (espera >= 300) begin $display("ERROR: busy no baja"); errores = errores + 1; end
        end
    endtask

    initial begin
        $dumpfile("acceso_TB.vcd");
        $dumpvars(0, acceso_TB);
        clk = 0;  reset = 1;  cs = 0;  rd = 0;  wr = 0;  addr = 0;  wdata = 0;
        init_done = 0;  busy_i = 1;  palabra = 32'h0;
        T_DONE = 0;  DONE = 0;  done_dir = 0;  done_esc = 0;  done_lec = 0;
        ce = 0;  cs_ = 0;  cd = 0;  cw = 0;  cl = 0;
        errores = 0;  n_ev = 0;  n_esp = 0;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        // durante la inicialización la CPU ve ocupado
        repeat (10) @(negedge clk);
        if (wbusy !== 1'b1 || rbusy !== 1'b1) begin $display("ERROR: no hay busy durante la inicializacion"); errores = errores + 1; end
        // INICIALIZACIÓN baja busy_i (I_END) un ciclo antes de init_done (I_DONE):
        // ACCESO sigue en A_INIT y debe seguir ocupado
        busy_i = 0;
        repeat (2) @(negedge clk);
        if (wbusy !== 1'b1 || rbusy !== 1'b1) begin $display("ERROR: busy baja antes de que ACCESO pueda capturar (A_INIT)"); errores = errores + 1; end
        init_done = 1;
        repeat (3) @(negedge clk);
        if (wbusy !== 1'b0 || rbusy !== 1'b0) begin $display("ERROR: busy activo en reposo"); errores = errores + 1; end

        // escritura en la memoria 2 (addr[24:23] = 10)
        n_esp = 0;
        esp(EV_SEL | 2'b10);
        esp(EV_CEON);   esp(EV_TGO | SEL_DEC);
        esp(EV_START | {8'h38, 1'b1, 1'b1});
        esp(EV_GODIR);
        esp(EV_GOESC);
        esp(EV_CEOFF);  esp(EV_TGO | SEL_CPH);
        peticion(1'b1, 25'h100_0124, 32'h1122_3344);
        revisar_ordenes("escritura");

        // lectura en la memoria 3 (addr[24:23] = 11)
        palabra = 32'hA5A5_5A5A;
        n_esp = 0;
        esp(EV_SEL | 2'b11);
        esp(EV_CEON);   esp(EV_TGO | SEL_DEC);
        esp(EV_START | {8'hEB, 1'b1, 1'b1});
        esp(EV_GODIR);
        esp(EV_GOLEC);
        esp(EV_CEOFF);  esp(EV_TGO | SEL_CPH);
        peticion(1'b0, 25'h1FF_FFFC, 32'h0);
        revisar_ordenes("lectura");
        if (rdata !== 32'hA5A5_5A5A) begin $display("ERROR: rdata = %h", rdata); errores = errores + 1; end

        // una petición sin cs no hace nada
        n_ev = 0;
        @(negedge clk) wr = 1;
        @(negedge clk) wr = 0;
        repeat (5) @(negedge clk);
        if (n_ev != 0 || wbusy) begin $display("ERROR: se atendio una peticion sin cs"); errores = errores + 1; end

        if (errores == 0) $display("PASS: acceso captura la peticion, sigue E7 en escritura y lectura y maneja wbusy / rbusy y rdata");
        else              $display("FAIL: acceso, %0d errores", errores);
        $finish;
    end
endmodule
