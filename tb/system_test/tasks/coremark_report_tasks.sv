// CoreMark port ABI: eight little-endian words, including trailing padding.
logic [31:0] coremark_report_addr;

initial begin : coremark_report_setup
    int addr_handle;
    addr_handle = $fopen({`INSTR_HEX_FILE, ".report_addr"}, "r");
    if (addr_handle == 0)
        $fatal(1, "Could not open CoreMark report address file; rebuild the CoreMark images");
    if ($fscanf(addr_handle, "%h", coremark_report_addr) != 1)
        $fatal(1, "Could not read CoreMark report address");
    $fclose(addr_handle);

    // The complete 32-byte report must fit in DMEM.
    if ($isunknown(coremark_report_addr) || coremark_report_addr[1:0] != 0 ||
        coremark_report_addr < 32'h20000000 ||
        coremark_report_addr > 32'h20000000 + $size(u_riscv_top.u_mem_top.u_data_mem.RAM) * 4 - 32)
        $fatal(1, "Invalid CoreMark report address: %h", coremark_report_addr);
end

task automatic dump_coremark_report(input logic completed);
    int fd;
    int report_index;
    logic [31:0] words [0:7];

    fd = $fopen({`DUMP_PATH, "/coremark_report.log"}, "w");
    if (fd == 0)
        $fatal(1, "Could not open coremark_report.log");

    $fdisplay(fd, "report_addr: 0x%08h", coremark_report_addr);
    if (!completed) begin
        $fdisplay(fd, "status: incomplete (timeout)");
    end else begin
        report_index = (coremark_report_addr - 32'h20000000) >> 2;
        for (int i = 0; i < 8; i++)
            words[i] = u_riscv_top.u_mem_top.u_data_mem.RAM[report_index + i];

        $fdisplay(fd, "status: complete");
        $fdisplay(fd, "magic: 0x%08h", words[0]);
        $fdisplay(fd, "total_ticks: %0d", words[1]);
        $fdisplay(fd, "iterations: %0d", words[2]);
        $fdisplay(fd, "size: %0d", words[3]);
        $fdisplay(fd, "total_errors: %0d", $signed(words[4]));
        $fdisplay(fd, "seedcrc: 0x%04h", words[5][15:0]);
        $fdisplay(fd, "crclist: 0x%04h", words[5][31:16]);
        $fdisplay(fd, "crcmatrix: 0x%04h", words[6][15:0]);
        $fdisplay(fd, "crcstate: 0x%04h", words[6][31:16]);
        $fdisplay(fd, "crcfinal: 0x%04h", words[7][15:0]);
    end
    $fclose(fd);

    // The port writes magic first; only the completion CSR makes the report ready.
    if (completed && words[0] !== 32'h434D524B)
        $fatal(1, "Invalid CoreMark report magic: %h", words[0]);
endtask
