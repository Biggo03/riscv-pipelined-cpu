module fpga_clk_gen (
    input logic ref_clk_i,
    input logic reset_i,

    output logic sys_clk_o,
    output logic sys_clk_lock_o
);

    clk_wiz_0 clk_wizard (
        .clk_in1 (ref_clk_i),
        .reset   (reset_i),

        .clk_out1 (sys_clk_o),
        .locked   (sys_clk_lock_o)
    );

endmodule
