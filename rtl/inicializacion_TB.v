`timescale 1ns/1ps
// =============================================================================
// inicializacion_TB.v · Testbench automático de inicializacion.v
// (B6 / E6_INICIALIZACION)
// El testbench hace de ESPERA y SERIAL y registra cada orden de la FSM.
// Comprueba la secuencia completa: reset, ESPERA(T_PWR), y para cada una de
// las 4 memorias: sel_o = chip y, por cada comando 0x66, 0x99, 0x35:
// ACTIVAR_CHIP(), SERIAL(TX, {CMD[k], 24'b0}, 8), LIBERAR_CHIP(T_GAP); al
// final qpi = 1, sel_o = 00 e init_done = 1 permanente; busy_i solo mientras
// dura la inicialización.
// =============================================================================
module inicializacion_TB;
    localparam TX = 2'b00, D_CMD = 3'b001;
    localparam SEL_PWR = 2'b00, SEL_DEC = 2'b01, SEL_GAP = 2'b10;
    localparam EV_CEOFF = 16'h1000, EV_CEON = 16'h2000, EV_TGO = 16'h3000,
               EV_START = 16'h4000, EV_SELCHIP = 16'h7000, EV_SELCLR = 16'h8000,
               EV_QPI = 16'h9000, EV_DONE = 16'hA000;

    reg         clk, reset, T_DONE, DONE;
    wire        busy_i, init_done, ce_on, ce_off, sel_ld_chip, sel_clr, qpi_set, t_go, start;
    wire [1:0]  chip, t_sel, dir;
    wire [2:0]  d_sel;
    wire [3:0]  ciclos;
    wire [31:0] dato_cmd;
    integer     errores;

    inicializacion dut (
        .clk(clk), .reset(reset), .busy_i(busy_i), .init_done(init_done),
        .ce_on(ce_on), .ce_off(ce_off), .sel_ld_chip(sel_ld_chip), .sel_clr(sel_clr),
        .chip(chip), .qpi_set(qpi_set),
        .t_go(t_go), .t_sel(t_sel), .T_DONE(T_DONE),
        .start(start), .dir(dir), .d_sel(d_sel), .ciclos(ciclos),
        .dato_cmd(dato_cmd), .DONE(DONE)
    );

    always #18.519 clk = ~clk;

    // ------------------------------------- ESPERA y SERIAL simulados
    integer ce, cs_;
    always @(posedge clk) begin
        T_DONE <= 0;  DONE <= 0;
        if (t_go)  ce  <= 3; else if (ce  > 0) begin ce  <= ce  - 1; if (ce  == 1) T_DONE <= 1; end
        if (start) cs_ <= 5; else if (cs_ > 0) begin cs_ <= cs_ - 1; if (cs_ == 1) DONE   <= 1; end
    end

    // ------------------------------------- registro de órdenes
    reg [15:0] reg_ev [0:255];
    reg [15:0] esp_ev [0:255];
    integer    n_ev, n_esp, visto_done, i, c, k;
    always @(posedge clk) begin
        if (!reset && n_ev < 250) begin
            if (ce_off)      begin reg_ev[n_ev] = EV_CEOFF;                                     n_ev = n_ev + 1; end
            if (ce_on)       begin reg_ev[n_ev] = EV_CEON;                                      n_ev = n_ev + 1; end
            if (sel_clr)     begin reg_ev[n_ev] = EV_SELCLR;                                    n_ev = n_ev + 1; end
            if (sel_ld_chip) begin reg_ev[n_ev] = EV_SELCHIP | chip;                            n_ev = n_ev + 1; end
            if (t_go)        begin reg_ev[n_ev] = EV_TGO | t_sel;                               n_ev = n_ev + 1; end
            if (start)       begin reg_ev[n_ev] = EV_START | {dato_cmd[31:24], dir == TX && d_sel == D_CMD, ciclos[3]};
                                   n_ev = n_ev + 1; end
            if (qpi_set)     begin reg_ev[n_ev] = EV_QPI;                                       n_ev = n_ev + 1; end
            if (init_done && !visto_done) begin reg_ev[n_ev] = EV_DONE;  visto_done = 1;        n_ev = n_ev + 1; end
        end
    end

    task esp;  input [15:0] c_;  begin esp_ev[n_esp] = c_;  n_esp = n_esp + 1;  end  endtask

    reg [7:0] cmd_k;
    initial begin
        $dumpfile("inicializacion_TB.vcd");
        $dumpvars(0, inicializacion_TB);
        clk = 0;  reset = 1;  T_DONE = 0;  DONE = 0;  ce = 0;  cs_ = 0;
        errores = 0;  n_ev = 0;  n_esp = 0;  visto_done = 0;

        // secuencia esperada (E6)
        esp(EV_CEOFF);  esp(EV_SELCLR);                 // I_RESET
        esp(EV_TGO | SEL_PWR);                          // ESPERA(T_PWR)
        for (c = 0; c < 4; c = c + 1) begin
            esp(EV_SELCHIP | c);                        // sel_o = chip
            for (k = 0; k < 3; k = k + 1) begin
                cmd_k = (k == 0) ? 8'h66 : (k == 1) ? 8'h99 : 8'h35;
                esp(EV_CEON);  esp(EV_TGO | SEL_DEC);   // ACTIVAR_CHIP()
                esp(EV_START | {cmd_k, 1'b1, 1'b1});    // SERIAL(TX, {CMD[k], 24'b0}, 8)
                esp(EV_CEOFF); esp(EV_TGO | SEL_GAP);   // LIBERAR_CHIP(T_GAP)
            end
        end
        esp(EV_SELCLR);  esp(EV_QPI);                   // I_END: qpi = 1 ; sel_o = 00
        esp(EV_DONE);                                   // I_DONE

        repeat (3) @(posedge clk);
        if (busy_i !== 1'b1) begin $display("ERROR: busy_i no esta activo en reset"); errores = errores + 1; end
        @(negedge clk) reset = 0;

        i = 0;
        while (!init_done && i < 5000) begin @(negedge clk); i = i + 1; end
        if (busy_i !== 1'b0) begin $display("ERROR: busy_i sigue activo al terminar"); errores = errores + 1; end
        repeat (50) @(negedge clk);
        if (init_done !== 1'b1) begin $display("ERROR: init_done no se mantiene"); errores = errores + 1; end

        if (n_ev != n_esp) begin
            $display("ERROR: %0d ordenes (esperadas %0d)", n_ev, n_esp);
            errores = errores + 1;
        end
        for (i = 0; i < n_esp && i < n_ev; i = i + 1)
            if (reg_ev[i] !== esp_ev[i]) begin
                $display("ERROR: orden %0d = %h (esperada %h)", i, reg_ev[i], esp_ev[i]);
                errores = errores + 1;
            end

        if (errores == 0) $display("PASS: inicializacion envia 0x66, 0x99, 0x35 a las 4 memorias y termina con qpi = 1 e init_done");
        else              $display("FAIL: inicializacion, %0d errores", errores);
        $finish;
    end
endmodule
