CC_FLAGS = -march=$(ARCH) -mabi=$(ABI) -O2 -std=gnu11 -I$(COMMON_DIR) -I$(PLATFORM_DIR) \
           -msmall-data-limit=8 -fno-builtin-printf -fno-builtin

C_PROGRAMS := $(notdir $(patsubst %/,%,$(sort $(dir $(wildcard $(C_DIR)/*/*.c)))))
C_ELFS := $(foreach p,$(C_PROGRAMS),build/c/$(p)/$(p).elf)
C_HEADERS := $(wildcard $(COMMON_DIR)/*.h $(PLATFORM_DIR)/*.h)

.PHONY: c c-clean
c: $(call program_images,$(C_ELFS)) $(C_ELFS:.elf=.data.hex)

$(STARTUP_OBJ): $(STARTUP) Makefile mk/c.mk
	@mkdir -p $(@D)
	$(CC) $(CC_FLAGS) -c -o $@ $<

# Track all translation units and local headers in each program directory.
$(foreach p,$(C_PROGRAMS),$(eval build/c/$(p)/$(p).elf: $(wildcard $(C_DIR)/$(p)/*.c $(C_DIR)/$(p)/*.h)))

$(C_ELFS): $(STARTUP_OBJ) $(LINKER) $(C_HEADERS) Makefile mk/c.mk
	@mkdir -p $(@D)
	$(CC) $(CC_FLAGS) -nostdlib -T $(LINKER) -o $@ $(STARTUP_OBJ) $(filter %.c,$^) -lgcc

c-clean:
	rm -rf -- build/c build/platform
