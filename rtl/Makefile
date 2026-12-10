# =============================================================================
# Makefile del periférico SPI-RAM (perip_spiram / spiram_ctrl)
# Basado en el Makefile de referencia del curso (sim, sim_post_syn, svg, clean).
#
# TARGET es el módulo que se simula, sintetiza o dibuja. Por defecto es el
# módulo superior del proyecto (perip_spiram). Para otro módulo:
#     make sim          TARGET=serial
#     make sim_post_syn TARGET=spiram_ctrl
#     make svg          TARGET=acceso
#
# Objetivos añadidos:
#     make test        corre los 13 testbenches sin abrir GTKWave y resume PASS/FAIL
#     make svg_todos   genera el .svg de todos los módulos (sin abrir el navegador)
# =============================================================================
TARGET ?= perip_spiram
ICE40_SIM_CELLS=./lattice_sim/cells_sim_ecp5.v
VISOR  ?= google-chrome
# Dibujante de los .svg: netlist2svg (el de las herramientas del curso) o, si no
# está instalado, netlistsvg. Se puede forzar con: make svg SVG_RENDER=netlistsvg
SVG_RENDER ?= $(shell command -v netlist2svg >/dev/null 2>&1 && echo netlist2svg || echo netlistsvg)

# Núcleo del controlador (B0): spiram_ctrl y los módulos que instancia
NUCLEO = spiram_ctrl.v inicializacion.v acceso.v decodificacion.v direccionamiento.v \
         escritura.v lectura.v pausa_cem.v serial.v espera.v reloj.v vigilante_cem.v

# Modelos de simulación de la placa (solo los usan los testbenches del diseño completo)
MODELOS = aps6404l_modelo.v sn74hcs138_modelo.v
# Modelo de la celda $_TBUF_ que Yosys deja en la netlist para los pines sio_io
MODELOS_SYN = tbuf_modelo.v

ifeq ($(TARGET), perip_spiram)
    OBJS     = perip_spiram.v $(NUCLEO)
    TB_EXTRA = $(MODELOS)
else ifeq ($(TARGET), spiram_ctrl)
    OBJS     = $(NUCLEO)
    TB_EXTRA = $(MODELOS)
else
    OBJS     = ${TARGET}.v
    TB_EXTRA =
endif

MODULOS = reloj espera vigilante_cem serial pausa_cem inicializacion acceso \
          decodificacion direccionamiento escritura lectura spiram_ctrl perip_spiram

.PHONY: sim sim_post_syn svg svg_todos test correr clean clean_svg

sim:
	rm -f a.out *.vcd
	iverilog  -DBENCH $(TARGET)_TB.v $(OBJS) $(TB_EXTRA)
	vvp a.out
	gtkwave $(TARGET)_TB.vcd $(TARGET)_sim.gtkw

sim_post_syn: $(ICE40_SIM_CELLS)
	yosys -v3 -l synth.log -p 'synth_ecp5 -top $(TARGET) -json $(TARGET).json; write_verilog -attr2comment $(TARGET)_synth.v' $(OBJS)
	iverilog  -I ./lattice_sim  $(TARGET)_TB.v $(TARGET)_synth.v $(ICE40_SIM_CELLS) $(MODELOS_SYN) $(TB_EXTRA)
	vvp a.out
	gtkwave $(TARGET)_TB.vcd $(TARGET)_sim.gtkw

# Biblioteca de celdas: carpeta lattice_sim del curso, copiada sin cambios
# (femtoRV/basic/rtl/cores/ws2812/lattice_sim). Sus .vh tienen guardas `ifndef;
# la copia instalada con Yosys no las tiene y declara dos veces los módulos de
# cells_ff.vh y cells_io.vh, por eso no se usa.
$(ICE40_SIM_CELLS):
	@echo "Falta $(ICE40_SIM_CELLS): copie aqui la carpeta lattice_sim del curso"
	@echo "(femtoRV/basic/rtl/cores/ws2812/lattice_sim)."
	@exit 1

svg: $(OBJS)
	rm -rf ${TARGET}.svg ${TARGET}_out.dot ${TARGET}.json
	yosys -p "prep -top ${TARGET}; memory_map; opt; opt_expr; techmap; abc -g AND,OR,XOR; write_json ${TARGET}.json" ${OBJS}
	yosys -p "read_verilog ${OBJS}; hierarchy -top ${TARGET}; proc; memory_map; opt; opt_expr; techmap; abc -g AND,OR,XOR; show -format dot -prefix ${TARGET}_out"
	$(SVG_RENDER) ${TARGET}.json -o ${TARGET}.svg
	$(VISOR) ${TARGET}.svg

svg_todos:
	@for m in $(MODULOS); do \
	    $(MAKE) --no-print-directory svg TARGET=$$m VISOR=true || exit 1; \
	done

# Simulación RTL sin GTKWave (la usa make test)
correr:
	@iverilog -DBENCH -o $(TARGET)_TB.out $(TARGET)_TB.v $(OBJS) $(TB_EXTRA)
	@vvp -n $(TARGET)_TB.out

test:
	@fallos=0; \
	for m in $(MODULOS); do \
	    r=$$($(MAKE) -s --no-print-directory correr TARGET=$$m 2>&1 | grep -E "^(PASS|FAIL)"); \
	    [ -z "$$r" ] && r="FAIL: no termino o no compilo"; \
	    printf "%-18s %s\n" "$$m" "$$r"; \
	    echo "$$r" | grep -q "^PASS" || fallos=$$((fallos + 1)); \
	done; \
	echo "------------------------------------------------------------"; \
	echo "Modulos con fallas: $$fallos"; \
	[ $$fallos -eq 0 ]

clean:
	rm -rf *out *dot a.out *.vcd *json *_synth.v *log *rpt

# Los .svg son parte de la entrega: se borran solo con este objetivo
clean_svg:
	rm -f *.svg
