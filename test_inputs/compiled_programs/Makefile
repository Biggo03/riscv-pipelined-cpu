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

include make_asm.mk
include make_c.mk
include make_coremark.mk

all: asm c coremark

clean: asm-clean c-clean coremark-clean

.PHONY: all clean
