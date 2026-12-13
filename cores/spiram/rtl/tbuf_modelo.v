`timescale 1ns/1ps
// =============================================================================
// tbuf_modelo.v  ·  SOLO SIMULACIÓN POSTERIOR A SÍNTESIS (make sim_post_syn)
// Modelo de la celda $_TBUF_ (buffer tri-estado genérico de Yosys).
// synth_ecp5 no inserta buffers de E/S por defecto, así que los cuatro
// tri-estado de sio_io quedan en la netlist como celdas $_TBUF_, y
// cells_sim_ecp5.v no trae su modelo.
// =============================================================================
module \$_TBUF_ (A, E, Y);
    input  A, E;
    output Y;
    assign Y = E ? A : 1'bz;
endmodule
