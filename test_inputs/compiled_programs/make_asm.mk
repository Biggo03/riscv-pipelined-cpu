# Find all assembly tests (one per subdirectory)
ASM_DIRS := $(wildcard basic_asm_tests/*)
ASM_SRCS := $(foreach d,$(ASM_DIRS),$(wildcard $(d)/*.s))
ASM_ELFS := $(ASM_SRCS:.s=.elf)
ASM_HEXS := $(ASM_SRCS:.s=.text.hex)
ASM_DUMPS := $(ASM_SRCS:.s=.dump)


# Default: build all assembly tests
asm: $(ASM_ELFS) $(ASM_HEXS) $(ASM_DUMPS) $(call main_mem_hex,$(ASM_HEXS))

# ELF from .s
%.elf: %.s $(LINKER)
	$(CC) -march=$(ARCH) -mabi=$(ABI) -nostdlib -T $(LINKER) -I $(COMMON_DIR) -o $@ $<

# HEX from ELF
%.text.hex: %.elf
	$(OBJCOPY) -O binary -j .text -j .init $< $*.text.bin
	hexdump -v -e '1/4 "%08x\n"' $*.text.bin > $@
	rm -f $*.text.bin

# DUMP from ELF
%.dump: %.elf
	$(OBJDUMP) -D $< > $@

# Clean
asm-clean:
	rm -f $(ASM_ELFS) $(ASM_HEXS) $(ASM_DUMPS) $(call main_mem_clean,$(ASM_HEXS))

.PHONY: asm asm-clean
