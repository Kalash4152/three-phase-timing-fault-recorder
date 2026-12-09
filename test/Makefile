SIM ?= icarus
TOPLEVEL_LANG := verilog
COCOTB_TOPLEVEL := tb
COCOTB_TEST_MODULES := test_recorder
export PYTHONPATH := $(abspath ../tools):$(PYTHONPATH)

ifeq ($(GATES),yes)
SIM_BUILD := sim_build/gl
SKY_VERILOG := $(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/verilog
VERILOG_SOURCES := $(SKY_VERILOG)/primitives.v $(SKY_VERILOG)/sky130_fd_sc_hd.v
VERILOG_SOURCES += $(abspath gate_level_netlist.v)
COMPILE_ARGS += -DGL_TEST -DFUNCTIONAL -DUSE_POWER_PINS -DSIM -DUNIT_DELAY=\#1
else
SIM_BUILD := sim_build/rtl
VERILOG_SOURCES := $(sort $(wildcard $(abspath ../src)/*.sv))
endif

VERILOG_SOURCES += $(abspath tb.sv)
include $(shell cocotb-config --makefiles)/Makefile.sim
