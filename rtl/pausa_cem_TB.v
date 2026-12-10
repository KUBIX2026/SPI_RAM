`timescale 1ns/1ps
// =============================================================================
// pausa_cem_TB.v · Testbench automático de pausa_cem.v (B5 / E5_PAUSA_CEM)
// El testbench hace de ESPERA, SERIAL y DIRECCIONAMIENTO (responden con su
// pulso de fin unos ciclos después de la llamada) y registra cada orden de la
// FSM. Comprueba los tres caminos:
//   1) t_cem = 0: retorna en 2 ciclos sin tocar nada;
//   2) t_cem = 1, escritura: LIBERAR_CHIP(T_CPH), ACTIVAR_CHIP(), opcode y
//      dirección, y retorna;
//   3) t_cem = 1, lectura: lo mismo más los ciclos de espera (DUMMY).
// =============================================================================
module pausa_cem_TB;
    localparam TX = 2'b00, DUMMY = 2'b10;
    localparam D_CERO = 3'b000, D_OP = 3'b010;
    localparam SEL_DEC = 2'b01, SEL_CPH = 2'b11;
    // códigos del registro de órdenes
    localparam EV_CEOFF = 16'h1000, EV_CEON = 16'h2000, EV_TGO = 16'h3000,
               EV_START = 16'h4000, EV_GODIR = 16'h5000, EV_FIN = 16'h6000;

    reg        clk, reset, go_pau, t_cem, we_r;
    reg        T_DONE, DONE, done_dir;
    wire       done_pau, ce_off, ce_on, t_go, start, go_dir;
    wire [1:0] t_sel, dir;
    wire [2:0] d_sel;
    wire [3:0] ciclos;
    integer    errores;

    pausa_cem dut (                      // N_DUMMY por defecto = 6
        .clk(clk), .reset(reset), .go_pau(go_pau), .done_pau(done_pau),
        .t_cem(t_cem), .we_r(we_r), .ce_off(ce_off), .ce_on(ce_on),
        .t_go(t_go), .t_sel(t_sel), .T_DONE(T_DONE),
        .start(start), .dir(dir), .d_sel(d_sel), .ciclos(ciclos), .DONE(DONE),
        .go_dir(go_dir), .done_dir(done_dir)
    );

    always #18.519 clk = ~clk;

    // ------------------------------------- ESPERA, SERIAL y DIRECCIONAMIENTO simulados
    integer ce, cs_, cd;
    always @(posedge clk) begin
        T_DONE <= 0;  DONE <= 0;  done_dir <= 0;
        if (t_go)        ce  <= 3; else if (ce  > 0) begin ce  <= ce  - 1; if (ce  == 1) T_DONE   <= 1; end
        if (start)       cs_ <= 4; else if (cs_ > 0) begin cs_ <= cs_ - 1; if (cs_ == 1) DONE     <= 1; end
        if (go_dir)      cd  <= 3; else if (cd  > 0) begin cd  <= cd  - 1; if (cd  == 1) done_dir <= 1; end
    end

    // ------------------------------------- registro de órdenes
    reg [15:0] reg_ev [0:63];
    reg [15:0] esp_ev [0:63];
    integer    n_ev, n_esp, ciclo, ciclo_go, ciclo_fin;
    always @(posedge clk) begin
        ciclo = ciclo + 1;
        if (!reset) begin
            if (ce_off)   begin reg_ev[n_ev] = EV_CEOFF;                         n_ev = n_ev + 1; end
            if (ce_on)    begin reg_ev[n_ev] = EV_CEON;                          n_ev = n_ev + 1; end
            if (t_go)     begin reg_ev[n_ev] = EV_TGO | t_sel;                   n_ev = n_ev + 1; end
            if (start)    begin reg_ev[n_ev] = EV_START | {dir, d_sel, ciclos};  n_ev = n_ev + 1; end
            if (go_dir)   begin reg_ev[n_ev] = EV_GODIR;                         n_ev = n_ev + 1; end
            if (done_pau) begin reg_ev[n_ev] = EV_FIN;  ciclo_fin = ciclo;       n_ev = n_ev + 1; end
        end
    end

    task esp;  input [15:0] c;  begin esp_ev[n_esp] = c;  n_esp = n_esp + 1;  end  endtask

    task llamar_y_comparar;
        input        cem;
        input        we;
        input [8*24-1:0] nombre;
        integer i, espera;
        begin
            n_ev = 0;  ciclo_fin = -1;
            @(negedge clk);  go_pau = 1;  t_cem = cem;  we_r = we;  ciclo_go = ciclo + 1;
            @(negedge clk);  go_pau = 0;
            espera = 0;
            while (ciclo_fin < 0 && espera < 300) begin @(negedge clk); espera = espera + 1; end
            repeat (3) @(negedge clk);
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

    initial begin
        $dumpfile("pausa_cem_TB.vcd");
        $dumpvars(0, pausa_cem_TB);
        clk = 0;  reset = 1;  go_pau = 0;  t_cem = 0;  we_r = 0;
        T_DONE = 0;  DONE = 0;  done_dir = 0;  ce = 0;  cs_ = 0;  cd = 0;
        errores = 0;  n_ev = 0;  n_esp = 0;  ciclo = 0;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 0;

        // 1) sin aviso: retorna en 2 ciclos
        n_esp = 0;  esp(EV_FIN);
        llamar_y_comparar(1'b0, 1'b1, "sin pausa");
        if (ciclo_fin - ciclo_go != 1) begin
            $display("ERROR (sin pausa): done_pau a los %0d ciclos (esperado 2)", ciclo_fin - ciclo_go + 1);
            errores = errores + 1;
        end

        // 2) aviso en escritura
        n_esp = 0;
        esp(EV_CEOFF);  esp(EV_TGO | SEL_CPH);          // LIBERAR_CHIP(T_CPH)
        esp(EV_CEON);   esp(EV_TGO | SEL_DEC);          // ACTIVAR_CHIP()
        esp(EV_START | {TX, D_OP, 4'd2});               // SERIAL(TX, {OP, 24'b0}, 2)
        esp(EV_GODIR);                                  // DIRECCIONAMIENTO(addr_r)
        esp(EV_FIN);
        llamar_y_comparar(1'b1, 1'b1, "pausa en escritura");

        // 3) aviso en lectura: además los ciclos de espera
        n_esp = 0;
        esp(EV_CEOFF);  esp(EV_TGO | SEL_CPH);
        esp(EV_CEON);   esp(EV_TGO | SEL_DEC);
        esp(EV_START | {TX, D_OP, 4'd2});
        esp(EV_GODIR);
        esp(EV_START | {DUMMY, D_CERO, 4'd6});          // SERIAL(DUMMY, 32'b0, N_DUMMY)
        esp(EV_FIN);
        llamar_y_comparar(1'b1, 1'b0, "pausa en lectura");

        if (errores == 0) $display("PASS: pausa_cem sigue los tres caminos de E5 (sin pausa, escritura y lectura)");
        else              $display("FAIL: pausa_cem, %0d errores", errores);
        $finish;
    end
endmodule
