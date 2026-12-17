# Directories
COMMON_DIR = common

.DEFAULT_GOAL := all

# Toolchain
CROSS_COMPILE ?= riscv64-unknown-elf-

CC      := $(CROSS_COMPILE)gcc
OBJCOPY := $(CROSS_COMPILE)objcopy
OBJDUMP := $(CROSS_COMPILE)objdump
NM      := $(CROSS_COMPILE)nm

# RISC-V Target
ARCH = rv32i_zicsr
ABI  = ilp32

# Shared linker
LINKER    = linker.ld

MEM_DATA_WIDTHS ?= 64
mem_widths := $(sort $(MEM_DATA_WIDTHS))
ifeq ($(mem_widths),)
$(error MEM_DATA_WIDTHS must contain at least one width)
endif

# Quote the width list as one shell argument, including any embedded quotes.
quoted_mem_widths := '$(subst ','"'"',$(MEM_DATA_WIDTHS))'

# Check for AWK rounding before dividing out factors of two.
define check_mem_widths
function invalid(token) {
    print token;
    exit 1;
}

{
    for (i = 1; i <= NF; i++) {
        token = $$i;
        if (token !~ /^[1-9][0-9]*$$/) invalid(token);

        width = token + 0;
        if (width < 32) invalid(token);
        if (("w" token) != ("w" sprintf("%.0f", width))) invalid(token);

        remaining = width;
        while (remaining % 2 == 0) remaining /= 2;
        if (remaining != 1) invalid(token);
    }
}
endef

invalid_mem_width := $(shell printf '%s\n' $(quoted_mem_widths) | awk '$(check_mem_widths)')
ifneq ($(.SHELLSTATUS),0)
$(error Invalid MEM_DATA_WIDTHS entry '$(invalid_mem_width)'. Use powers of two of at least 32 bits without leading zeros)
endif

main_mem_hex = $(foreach width,$(mem_widths),$(patsubst %.text.hex,%.main_mem.$(width).hex,$(1)))
main_mem_clean = $(wildcard $(patsubst %.text.hex,%.main_mem.*.hex,$(1)))

# Prepend each instruction so the lowest address is in the low 32 bits.
define pack_main_mem_hex
	awk -v width=$(1) '\
	    BEGIN { words_per_entry = width / 32 } \
	    /^[[:space:]]*$$/ { next } \
	    { \
	        entry = $$1 entry; \
	        words_packed++; \
	        if (words_packed == words_per_entry) { \
	            print entry; \
	            entry = ""; \
	            words_packed = 0; \
	        } \
	    } \
	    END { \
	        if (words_packed == 0) exit; \
	        while (words_packed < words_per_entry) { \
	            entry = "00000000" entry; \
	            words_packed++; \
	        } \
	        print entry; \
	    }' "$<" > "$@.tmp"
	mv "$@.tmp" "$@"
endef

define main_mem_rule
%.main_mem.$(1).hex: %.text.hex Makefile
	$$(call pack_main_mem_hex,$(1))
endef

# Add a pattern rule for each requested filename suffix.
$(foreach width,$(mem_widths),$(eval $(call main_mem_rule,$(width))))

.PRECIOUS: %.text.hex

include make_asm.mk
include make_c.mk
include make_coremark.mk

all: asm c coremark

clean: asm-clean c-clean coremark-clean

.PHONY: all clean
