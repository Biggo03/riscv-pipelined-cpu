module main_mem_port_ctlr #(
    parameter int MEM_SIZE = 131_072,
    parameter int DATA_W = 64,
    parameter int BURST_LEN_W = 4,
    parameter int ADDR_W = 32,
    localparam int ENTRY_ADDR_W = $clog2(MEM_SIZE/(DATA_W/8))
) (
    input logic clk_i,
    input logic reset_i,

    // Request Interface
    input  logic                    req_valid_i,
    output logic                    req_ready_o,
    input  logic [ADDR_W-1:0]       req_addr_i,
    input  logic                    req_write_i,
    input  logic [DATA_W-1:0]       req_wdata_i,
    input  logic [(DATA_W/8)-1:0]   req_byte_en_i,
    input  logic [BURST_LEN_W-1:0]  req_len_i,

    // Response Interface
    output logic                    resp_valid_o,
    input  logic                    resp_ready_i,
    output logic                    resp_last_o,
    output logic                    resp_error_o,
    output logic [DATA_W-1:0]       resp_rdata_o,

    // Memory Interface
    output logic                    mem_en_o,
    output logic [ENTRY_ADDR_W-1:0] mem_entry_addr_o,
    output logic [(DATA_W/8)-1:0]   mem_byte_we_o,
    output logic [DATA_W-1:0]       mem_wdata_o,
    input  logic [DATA_W-1:0]       mem_rdata_i,
    input  logic                    mem_rvalid_i
);

    localparam entry_offset = $clog2(DATA_W/8);

    typedef enum logic [1:0] {
        IDLE  = 2'b00,
        READ  = 2'b01,
        WRITE = 2'b10
    } mem_ctlr_st_t;

    mem_ctlr_st_t mem_ctlr_present_st;
    mem_ctlr_st_t mem_ctlr_nxt_st;

    logic [BURST_LEN_W-1:0] beat_cntr_r;
    logic [BURST_LEN_W-1:0] beat_cntr_nxt;

    logic [BURST_LEN_W-1:0] req_len_r;
    logic [BURST_LEN_W-1:0] req_len_nxt;

    logic [ADDR_W-1:0] req_addr_r;
    logic [ADDR_W-1:0] req_addr_nxt;

    logic pending_valid_r;
    logic pending_valid_nxt;

    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            mem_ctlr_present_st <= IDLE;

            beat_cntr_r    <= 0;
            req_addr_r     <= 0;
            req_len_r      <= 0;

            pending_valid_r   <= 1'b0;
        end else begin
            mem_ctlr_present_st <= mem_ctlr_nxt_st;

            beat_cntr_r    <= beat_cntr_nxt;
            req_addr_r     <= req_addr_nxt;
            req_len_r      <= req_len_nxt;

            pending_valid_r <= pending_valid_nxt;
        end
    end

    assign resp_valid_o = (mem_ctlr_present_st == READ) && (pending_valid_r || mem_rvalid_i);

    always_comb begin
        mem_ctlr_nxt_st = mem_ctlr_present_st;

        req_len_nxt  = req_len_r;
        req_addr_nxt = req_addr_r;

        resp_last_o  = 1'b0;
        resp_error_o = 1'b0; // error un-implemented

        mem_en_o = 1'b0;
        mem_byte_we_o = '0;
        mem_wdata_o = 0;

        beat_cntr_nxt = beat_cntr_r;
        pending_valid_nxt = 1'b0;

        case (mem_ctlr_present_st)
            IDLE: begin
                req_ready_o = 1'b1;

                if (req_valid_i) begin
                    mem_ctlr_nxt_st = req_write_i ? WRITE : READ;

                    beat_cntr_nxt = 0;
                    req_len_nxt   = req_len_i;
                    req_addr_nxt  = req_addr_i;
                end
            end

            READ: begin
                req_ready_o = 1'b0;
                resp_last_o = (beat_cntr_r == req_len_r);

                if (resp_valid_o) begin
                    if (resp_ready_i) begin
                        if (resp_last_o) begin
                            mem_ctlr_nxt_st = IDLE;

                            mem_en_o = 1'b0;
                            pending_valid_nxt = 1'b0;
                            beat_cntr_nxt = 0;
                        end else begin
                            mem_en_o          = 1'b1;
                            pending_valid_nxt = 1'b0;
                            beat_cntr_nxt = beat_cntr_r + 1;
                        end
                    end else begin
                        mem_en_o          = 1'b0;
                        pending_valid_nxt = 1'b1;
                    end
                end else begin
                    mem_en_o          = 1'b1;
                    pending_valid_nxt = 1'b0;
                end
            end

            WRITE: begin
                req_ready_o = 1'b0;
                resp_last_o = (beat_cntr_r == req_len_r);

            end

            default: begin
                req_ready_o = 1'b0;
                mem_ctlr_nxt_st = IDLE;
            end

        endcase
    end

    assign resp_rdata_o = mem_rdata_i;
    assign mem_entry_addr_o = (req_addr_r >> entry_offset) + beat_cntr_nxt;

endmodule
