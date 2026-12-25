# Each assembly test supplies its own _start.
ASM_SRCS := $(wildcard $(ASM_DIR)/*/*.s)
ASM_ELFS := $(patsubst $(ASM_DIR)/%.s,build/asm/%.elf,$(ASM_SRCS))

.PHONY: asm asm-clean
asm: $(call program_images,$(ASM_ELFS))

$(ASM_ELFS): build/asm/%.elf: $(ASM_DIR)/%.s $(LINKER) $(COMMON_DIR)/test_macros.s Makefile mk/asm.mk
	@mkdir -p $(@D)
	$(CC) -march=$(ARCH) -mabi=$(ABI) -nostdlib -T $(LINKER) -I $(COMMON_DIR) -o $@ $<

asm-clean:
	rm -rf -- build/asm
