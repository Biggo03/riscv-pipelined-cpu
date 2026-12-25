`ifndef CONFIGURATION_MACROS_SV
`define CONFIGURATION_MACROS_SV

// Processor-level hardware configuration defaults.
`ifndef MEM_SIZE
    `define MEM_SIZE 131072
`endif

`ifndef MEM_DATA_W
    `define MEM_DATA_W 64
    // Allowed values: 32, 64, 128, 256, 512
`endif

`endif
