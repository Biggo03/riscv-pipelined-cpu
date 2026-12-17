# CoreMark sources come from the submodule; runtime files belong to this repo.
COREMARK_DIR ?= coremark
COREMARK_ITERATIONS ?= 0
COREMARK_BUILD_DIR := benchmark_programs

COREMARK_SOURCES := $(addprefix $(COREMARK_DIR)/,core_list_join.c core_main.c core_matrix.c core_state.c core_util.c barebones/core_portme.c)
COREMARK_HEADERS := $(COREMARK_DIR)/coremark.h $(COREMARK_DIR)/barebones/core_portme.h
COREMARK_CFLAGS = -march=$(ARCH) -mabi=$(ABI) -O2 -std=gnu11 -ffreestanding -fno-builtin -fno-common \
                  -fno-delete-null-pointer-checks -fno-isolate-erroneous-paths-dereference -msmall-data-limit=8

COREMARK_SMOKE_ELF := $(COREMARK_BUILD_DIR)/coremark_smoke/coremark_smoke.elf
COREMARK_BENCHMARK_ELF := $(COREMARK_BUILD_DIR)/coremark_benchmark/coremark_benchmark.elf
COREMARK_ELFS := $(COREMARK_SMOKE_ELF) $(COREMARK_BENCHMARK_ELF)
COREMARK_FLAGS := $(COREMARK_ELFS:.elf=.flags)
COREMARK_DUMPS := $(COREMARK_ELFS:.elf=.dump)
COREMARK_TEXT_HEXS := $(COREMARK_ELFS:.elf=.text.hex)
COREMARK_DATA_HEXS := $(COREMARK_ELFS:.elf=.data.hex)
COREMARK_REPORT_ADDRS := $(COREMARK_ELFS:.elf=.text.hex.report_addr)

$(COREMARK_SMOKE_ELF) $(COREMARK_SMOKE_ELF:.elf=.flags): COREMARK_DEFINES = -DPERFORMANCE_RUN=1 -DCOREMARK_SMOKE=1 -DITERATIONS=1
$(COREMARK_BENCHMARK_ELF) $(COREMARK_BENCHMARK_ELF:.elf=.flags): COREMARK_DEFINES = -DPERFORMANCE_RUN=1 -DCOREMARK_SMOKE=0 -DITERATIONS=$(COREMARK_ITERATIONS)

coremark: coremark_smoke coremark_benchmark

coremark_smoke: $(COREMARK_SMOKE_ELF) $(COREMARK_SMOKE_ELF:.elf=.dump) \
                $(COREMARK_SMOKE_ELF:.elf=.text.hex) $(COREMARK_SMOKE_ELF:.elf=.data.hex) \
                $(call main_mem_hex,$(COREMARK_SMOKE_ELF:.elf=.text.hex)) \
                $(COREMARK_SMOKE_ELF:.elf=.text.hex.report_addr)

coremark_benchmark: $(COREMARK_BENCHMARK_ELF) $(COREMARK_BENCHMARK_ELF:.elf=.dump) \
                    $(COREMARK_BENCHMARK_ELF:.elf=.text.hex) $(COREMARK_BENCHMARK_ELF:.elf=.data.hex) \
                    $(call main_mem_hex,$(COREMARK_BENCHMARK_ELF:.elf=.text.hex)) \
                    $(COREMARK_BENCHMARK_ELF:.elf=.text.hex.report_addr)

# Only update the stamp when the configuration changes, including CLI overrides.
$(COREMARK_FLAGS): %.flags: coremark-force
	mkdir -p $(dir $@)
	@printf '%s\n' '$(CC)' '$(COREMARK_DIR)' '$(COREMARK_CFLAGS)' '$(COREMARK_DEFINES)' '$(STARTUP)' '$(LINKER)' > $@.tmp
	@if ! cmp -s $@.tmp $@; then mv $@.tmp $@; else rm -f $@.tmp; fi

$(COREMARK_ELFS): %.elf: $(COREMARK_SOURCES) $(COREMARK_HEADERS) $(STARTUP) $(LINKER) Makefile make_coremark.mk %.flags
	$(CC) $(COREMARK_CFLAGS) $(COREMARK_DEFINES) \
	    -I$(COREMARK_DIR) -I$(COREMARK_DIR)/barebones \
	    '-DFLAGS_STR="$(COREMARK_CFLAGS) $(COREMARK_DEFINES)"' \
	    -nostdlib -T $(LINKER) -o $@ $(STARTUP) $(COREMARK_SOURCES) -lgcc

# Use the linked symbol address, rather than assuming a fixed DMEM location.
$(COREMARK_REPORT_ADDRS): %.text.hex.report_addr: %.elf
	$(NM) --defined-only $< > $@.symbols.tmp
	awk '$$3 == "coremark_report" { address = $$1; count++ } END { if (count != 1) exit 1; print address }' $@.symbols.tmp > $@.tmp
	mv $@.tmp $@
	rm -f $@.symbols.tmp

# Reuse the .dump, .text.hex and .data.hex rules from the normal program flow.
coremark-clean:
	rm -f $(COREMARK_ELFS) $(COREMARK_FLAGS) $(COREMARK_FLAGS:=.tmp) \
	      $(COREMARK_DUMPS) $(COREMARK_TEXT_HEXS) $(COREMARK_DATA_HEXS) \
	      $(call main_mem_clean,$(COREMARK_TEXT_HEXS)) \
	      $(COREMARK_REPORT_ADDRS) $(COREMARK_REPORT_ADDRS:=.tmp) $(COREMARK_REPORT_ADDRS:=.symbols.tmp) \
	      $(COREMARK_ELFS:.elf=.text.bin) $(COREMARK_ELFS:.elf=.data.bin)

coremark-force:

.PHONY: coremark coremark_smoke coremark_benchmark coremark-clean coremark-force
