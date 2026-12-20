module fpga_top(
    input logic ref_clk_i,
    input logic user_reset_i
);

    logic sys_clk;
    logic sys_clk_lock;

    logic clk_reset;
    logic sys_reset;

    fpga_clk_gen u_clk_gen (
        .ref_clk_i      (ref_clk_i),
        .reset_i        (clk_reset),

        .sys_clk_o      (sys_clk),
        .sys_clk_lock_o (sys_clk_lock)
    );

    fpga_reset_ctlr u_fpga_reset_ctlr (
        .ref_clk_i      (ref_clk_i),

        .sys_clk_i      (sys_clk),
        .sys_clk_lock_i (sys_clk_lock),

        .reset_btn_i    (user_reset_i),

        .clk_reset_o    (clk_reset),
        .sys_reset_o    (sys_reset)
    );

endmodule
