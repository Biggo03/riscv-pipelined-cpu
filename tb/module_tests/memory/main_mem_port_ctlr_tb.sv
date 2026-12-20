`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "tb_macros.sv"

//==============================================================//
//  Module:       main_mem_port_ctlr_tb
//  File:         main_mem_port_ctlr_tb.sv
//  Description:  Tests request and response handshakes, bursts,
//                byte writes, and reset with synchronous main_mem.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   None.
//  Notes:        Port B initializes memory before testing port A.
//==============================================================//
module main_mem_port_ctlr_tb;
    localparam int MEM_SIZE = 256;
    localparam int DATA_W = 64;
    localparam int BYTE_LANES = DATA_W / 8;
    localparam int BURST_LEN_W = 4;
    localparam int ENTRY_COUNT = MEM_SIZE / BYTE_LANES;
    localparam int ENTRY_ADDR_W = $clog2(ENTRY_COUNT);
    localparam int WRITE_ENTRY = ENTRY_COUNT - 1;
    localparam logic [DATA_W-1:0] WRITE_DATA = 64'hfedc_ba98_7654_3210;
    localparam logic [BYTE_LANES-1:0] WRITE_MASK = 8'b1010_0101;

    logic clk = 0;
    logic reset = 1;

    logic                    req_valid = 0, req_ready;
    logic [31:0]             req_addr = '0;
    logic                    req_write = 0;
    logic [DATA_W-1:0]       req_wdata = '0;
    logic [BYTE_LANES-1:0]   req_byte_en = '0;
    logic [BURST_LEN_W-1:0]  req_len = '0;

    logic                    resp_valid, resp_ready = 0;
    logic                    resp_last, resp_error;
    logic [DATA_W-1:0]       resp_rdata;

    logic                    mem_en, mem_rvalid;
    logic [ENTRY_ADDR_W-1:0] mem_entry_addr;
    logic [BYTE_LANES-1:0]   mem_byte_we;
    logic [DATA_W-1:0]       mem_wdata, mem_rdata;

    logic                    init_en = 0;
    logic [ENTRY_ADDR_W-1:0] init_addr = '0;
    logic [DATA_W-1:0]       init_data = '0;

    logic [DATA_W-1:0] expected_data [0:ENTRY_COUNT-1];
    int error_cnt = 0;
    int accepted_requests = 0;
    int outstanding = 0;
    int mem_reads = 0;
    int mem_writes = 0;

    main_mem_port_ctlr #(
        .MEM_SIZE         (MEM_SIZE),
        .DATA_W           (DATA_W),
        .BURST_LEN_W      (BURST_LEN_W)
    ) u_main_mem_port_ctlr (
        .clk_i            (clk),
        .reset_i          (reset),

        .req_valid_i      (req_valid),
        .req_ready_o      (req_ready),
        .req_addr_i       (req_addr),
        .req_write_i      (req_write),
        .req_wdata_i      (req_wdata),
        .req_byte_en_i    (req_byte_en),
        .req_len_i        (req_len),

        .resp_valid_o     (resp_valid),
        .resp_ready_i     (resp_ready),
        .resp_last_o      (resp_last),
        .resp_error_o     (resp_error),
        .resp_rdata_o     (resp_rdata),

        .mem_en_o         (mem_en),
        .mem_entry_addr_o (mem_entry_addr),
        .mem_byte_we_o    (mem_byte_we),
        .mem_wdata_o      (mem_wdata),
        .mem_rdata_i      (mem_rdata),
        .mem_rvalid_i     (mem_rvalid)
    );

    main_mem #(
        .MEM_SIZE         (MEM_SIZE),
        .DATA_W           (DATA_W)
    ) u_main_mem (
        .clk_i            (clk),
        .reset_i          (reset),

        .en_a_i           (mem_en),
        .addr_a_i         (mem_entry_addr),
        .byte_we_a_i      (mem_byte_we),
        .wdata_a_i        (mem_wdata),
        .rdata_a_o        (mem_rdata),
        .rvalid_a_o       (mem_rvalid),

        .en_b_i           (init_en),
        .addr_b_i         (init_addr),
        .byte_we_b_i      ({BYTE_LANES{1'b1}}),
        .wdata_b_i        (init_data),
        .rdata_b_o        (),
        .rvalid_b_o       ()
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (reset) begin
            `CHECK((req_valid && req_ready) === 1'b0, "Request accepted during reset")
            `CHECK(resp_valid === 1'b0, "Response valid during reset")
            `CHECK(mem_en === 1'b0, "Memory enabled during reset")
            outstanding = 0;
        end else begin
            if (req_valid && req_ready) begin
                accepted_requests++;
                outstanding++;
            end
            if (resp_valid) begin
                `CHECK(outstanding > 0, "Response without an outstanding request")
                if (resp_ready && resp_last) outstanding--;
            end
            `CHECK(outstanding <= 1, "Accepted a second outstanding request")
        end

        if (mem_en) begin
            if (|mem_byte_we) mem_writes++;
            else              mem_reads++;
        end
    end

    // Stimulus tasks enter and return on falling edges.
    task automatic drive_request(
        input int entry,
        input int beats,
        input bit write,
        input logic [DATA_W-1:0] data = '0,
        input logic [BYTE_LANES-1:0] mask = '0
    );
        req_addr    = 32'(entry * BYTE_LANES);
        req_len     = BURST_LEN_W'(beats - 1);
        req_write   = write;
        req_wdata   = data;
        req_byte_en = mask;
        req_valid   = 1;
    endtask

    task automatic accept_request(input int accepted_before);
        // A queued request may be accepted on the prior completion edge.
        if (accepted_requests == accepted_before) begin
            do @(posedge clk); while (req_ready !== 1'b1);
            @(negedge clk);
        end
        req_valid = 0;
    endtask

    task automatic receive_response(
        input bit last,
        input bit write_ack,
        input logic [DATA_W-1:0] data,
        input int stall_cycles = 0
    );
        logic [DATA_W-1:0] held_data;
        resp_ready = (stall_cycles == 0);
        do @(posedge clk); while (resp_valid !== 1'b1);
        held_data = resp_rdata;

        // Even the unused write acknowledgement data is part of the held payload.
        for (int cycle = 0; cycle < stall_cycles; cycle++) begin
            `CHECK(resp_valid === 1'b1 && resp_last === last &&
                   resp_error === 1'b0 && resp_rdata === held_data,
                   "Response payload changed before acceptance")
            if (req_valid) begin
                `CHECK(req_ready === 1'b0, "Queued request was ready during a stalled response")
            end
            @(negedge clk);
            resp_ready = (cycle == stall_cycles - 1);
            @(posedge clk);
        end

        `CHECK(resp_valid === 1'b1 && resp_last === last && resp_error === 1'b0,
               "Incorrect response valid, last, or error")
        `CHECK(resp_rdata === held_data, "Response data changed on the acceptance edge")
        if (!write_ack) begin
            `CHECK(resp_rdata === data, "Read data %h, expected %h", resp_rdata, data)
        end
        @(negedge clk);
        resp_ready = 0;
    endtask

    task automatic check_read(input int entry, input int beats);
        int reads_before;
        int writes_before;
        reads_before = mem_reads;
        writes_before = mem_writes;
        drive_request(entry, beats, 0, '1, '1);
        accept_request(accepted_requests);
        for (int beat = 0; beat < beats; beat++) begin
            receive_response(beat == beats - 1, 0, expected_data[entry + beat],
                             (beat == 0 || beat == beats / 2 || beat == beats - 1) ? 3 : 0);
        end
        `CHECK(mem_reads == reads_before + beats && mem_writes == writes_before,
               "Unexpected memory access count for %0d-beat read", beats)
    endtask

    task automatic check_reset(
        input bit write,
        input bit accept_before_reset,
        input bit response_pending = 0
    );
        int reads_before;
        int writes_before;
        if (accept_before_reset) begin
            drive_request(WRITE_ENTRY, 1, write, ~WRITE_DATA, '1);
            accept_request(accepted_requests);
        end
        if (response_pending) begin
            do @(posedge clk); while (resp_valid !== 1'b1);
            @(negedge clk);
            // A write with a stalled acknowledgement has already reached memory.
            if (write) expected_data[WRITE_ENTRY] = ~WRITE_DATA;
        end
        reads_before = mem_reads;
        writes_before = mem_writes;
        reset = 1;
        resp_ready = 1;
        drive_request(WRITE_ENTRY, 1, write, ~WRITE_DATA, '1);
        repeat (3) @(negedge clk);
        `CHECK(mem_reads == reads_before && mem_writes == writes_before,
               "Memory access occurred during reset")
        req_valid = 0;
        reset = 0;
        repeat (2) @(negedge clk);
        `CHECK(resp_valid === 1'b0 && mem_reads == reads_before && mem_writes == writes_before,
               "Reset left a stale response or memory access")
        resp_ready = 0;
    endtask

    initial begin : run_tests
        int queued_before;
        int reads_before;
        int writes_before;

        dump_setup;
        @(negedge clk);
        reset = 0;

        // Give each entry different contents to expose incorrect burst addresses.
        for (int entry = 0; entry < ENTRY_COUNT; entry++) begin
            expected_data[entry] = 64'h0123_4567_89ab_cd00 + DATA_W'(entry);
            init_addr = ENTRY_ADDR_W'(entry);
            init_data = expected_data[entry];
            init_en = 1;
            @(negedge clk);
        end
        init_en = 0;

        check_read(1, 1);
        check_read(3, 3);
        check_read(8, 8);
        check_read(16, 2**BURST_LEN_W);

        // Complete an unmasked write with the requester ready for the acknowledgement.
        reads_before = mem_reads;
        writes_before = mem_writes;
        drive_request(0, 1, 1, WRITE_DATA, '1);
        accept_request(accepted_requests);
        receive_response(1, 1, '0);
        `CHECK(mem_reads == reads_before && mem_writes == writes_before + 1,
               "Full write must access memory exactly once")
        expected_data[0] = WRITE_DATA;
        check_read(0, 1);

        // Queue a write behind a stalled read, then a read behind the stalled ack.
        reads_before = mem_reads;
        writes_before = mem_writes;
        drive_request(2, 1, 0);
        accept_request(accepted_requests);
        queued_before = accepted_requests;
        drive_request(WRITE_ENTRY, 1, 1, WRITE_DATA, WRITE_MASK);
        receive_response(1, 0, expected_data[2], 3);
        accept_request(queued_before);
        queued_before = accepted_requests;
        drive_request(WRITE_ENTRY, 1, 0);

        for (int lane = 0; lane < BYTE_LANES; lane++) begin
            if (WRITE_MASK[lane]) expected_data[WRITE_ENTRY][8*lane +: 8] = WRITE_DATA[8*lane +: 8];
        end
        receive_response(1, 1, '0, 4);
        `CHECK(mem_writes == writes_before + 1, "Stalled write must access memory exactly once")
        accept_request(queued_before);
        receive_response(1, 0, expected_data[WRITE_ENTRY]);
        `CHECK(mem_reads == reads_before + 2, "Unexpected read count in queued transactions")

        // A zero-mask write still completes, without enabling either kind of RAM access.
        reads_before = mem_reads;
        writes_before = mem_writes;
        drive_request(WRITE_ENTRY, 1, 1, ~WRITE_DATA, '0);
        accept_request(accepted_requests);
        receive_response(1, 1, '0, 3);
        `CHECK(mem_reads == reads_before && mem_writes == writes_before,
               "Zero-mask write accessed memory")
        check_read(WRITE_ENTRY, 1);

        // Check reset while idle, before a RAM access, and with a stalled response.
        check_reset(0, 0);
        check_reset(1, 0);
        check_reset(0, 1);
        check_reset(1, 1);
        check_read(WRITE_ENTRY, 1);
        check_reset(0, 1, 1);
        check_reset(1, 1, 1);
        check_read(WRITE_ENTRY, 1);
        `CHECK(outstanding == 0, "A transaction did not complete")

        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end

    initial begin
        #10000;
        `CHECK(1'b0, "Timed out waiting for a request or response handshake")
        $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
