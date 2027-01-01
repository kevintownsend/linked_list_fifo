YOSYS ?= yosys
VIVADO ?= vivado

# The simulation takes seconds, so skipping C++ optimization makes `make sim` faster overall.
VERILATOR_FLAGS := -Wall -y rtl -j 4 -MAKEFLAGS OPT_FAST=-O0
# Traced builds get their own directory, so that changing TRACE never reuses the wrong build.
SIM_DIR := build/sim
ifeq ($(TRACE),1)
VERILATOR_FLAGS += --trace-fst +define+TRACE
SIM_DIR := build/trace
endif

.PHONY: sim lint synth_yosys synth clean

sim: $(SIM_DIR)/Vlinked_list_fifo_tb
	$<

$(SIM_DIR)/Vlinked_list_fifo_tb: tb/linked_list_fifo_tb.sv rtl/linked_list_fifo.sv makefile
	mkdir -p $(SIM_DIR)
	verilator $(VERILATOR_FLAGS) -Wno-DECLFILENAME --binary --Mdir $(SIM_DIR) --top-module linked_list_fifo_tb $<

lint:
	verilator -Wall --lint-only rtl/linked_list_fifo.sv

# Also checks that there are no latches, and that the shared memory became a block RAM.
synth_yosys:
	$(YOSYS) -q -p "read_verilog -sv rtl/linked_list_fifo.sv; chparam -set WIDTH 32 -set DEPTH 1024 linked_list_fifo; \
	synth_xilinx -top linked_list_fifo; select -assert-none t:\$$dlatch* t:LD*; select -assert-min 1 t:RAMB*; tee -o /dev/stdout stat"

synth:
	$(VIVADO) -mode batch -nojournal -nolog -source syn/synth.tcl

clean:
	rm -rf build
