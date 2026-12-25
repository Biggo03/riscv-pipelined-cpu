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

PLATFORM_DIR := platform
COMMON_DIR   := tests/common
ASM_DIR      := tests/asm
C_DIR        := tests/c
STARTUP      := $(PLATFORM_DIR)/_start.s
STARTUP_OBJ  := build/platform/_start.o
LINKER       := $(PLATFORM_DIR)/linker.ld
COREMARK_DIR ?= benchmarks/coremark
COREMARK_BUILD_DIR := build/benchmarks

.DELETE_ON_ERROR:
.PHONY: all clean
all: asm c coremark images
clean: asm-clean c-clean coremark-clean images-clean

include mk/images.mk
include mk/asm.mk
include mk/c.mk
include mk/coremark.mk
