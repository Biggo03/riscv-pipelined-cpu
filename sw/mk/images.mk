MEM_SIZE ?= 131072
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

# Full-depth test images for fixed IMEM/DMEM and configurable main memory.
quoted_mem_size := '$(subst ','"'"',$(MEM_SIZE))'
valid_mem_size := $(shell printf '%s\n' $(quoted_mem_size) | awk -v widths=$(quoted_mem_widths) '\
    NR != 1 || !/^[1-9][0-9]*$$/ { exit 1 } \
    { n = split(widths, w, " "); for (i = 1; i <= n; i++) if ($$1 % (w[i] / 8)) exit 1 }')
ifneq ($(.SHELLSTATUS),0)
$(error MEM_SIZE must be a positive byte count divisible by each requested entry size)
endif

# Layout names encode capacity in bytes and entry width in bits.
image_layouts := $(sort 16384.32 $(addprefix $(MEM_SIZE).,$(mem_widths)))
test_images := $(foreach pattern,blank incrementing,$(addprefix build/images/$(pattern).,$(addsuffix .hex,$(image_layouts))))

.PHONY: images images-clean
images: $(test_images)

$(test_images): mk/images.mk
	@mkdir -p $(@D)
	awk -v filename='$(@F)' 'BEGIN { \
	    split(filename, fields, /[.]/); \
	    width = fields[3]; \
	    depth = fields[2] / (width / 8); \
	    for (i = 0; i < depth; i++) \
	        printf "%0*x\n", width / 4, (fields[1] == "blank" ? 0 : i); \
	}' > $@

images-clean:
	rm -rf -- build/images

main_mem_hex = $(foreach width,$(mem_widths),$(patsubst %.text.hex,%.main_mem.$(width).hex,$(1)))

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
%.main_mem.$(1).hex: %.text.hex mk/images.mk
	$$(call pack_main_mem_hex,$(1))
endef

# Add a pattern rule for each requested filename suffix.
$(foreach width,$(mem_widths),$(eval $(call main_mem_rule,$(width))))

.PRECIOUS: %.text.hex

# Shared program outputs. Assembly tests have no generated data image.
program_images = $(1) $(1:.elf=.dump) $(1:.elf=.text.hex) $(call main_mem_hex,$(1:.elf=.text.hex))

%.dump: %.elf mk/images.mk
	$(OBJDUMP) -D $< > $@

%.text.hex: %.elf mk/images.mk
	$(OBJCOPY) -O binary -j .text -j .init $< $*.text.bin
	hexdump -v -e '1/4 "%08x\n"' $*.text.bin > $@
	rm -f $*.text.bin

%.data.hex: %.elf mk/images.mk
	$(OBJCOPY) -O binary -j .rodata -j .data -j .sdata $< $*.data.bin
	hexdump -v -e '1/4 "%08x\n"' $*.data.bin > $@
	rm -f $*.data.bin
