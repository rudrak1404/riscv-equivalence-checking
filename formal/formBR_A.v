// L2c: BEQ + RAW-forwarding-into-branch template for DUT-A. Expected: PASS for all gaps.
module formBR_A(input clk);

  (* anyconst *) wire [11:0] i1;
  (* anyconst *) wire [11:0] i2;
  (* anyconst *) wire [1:0]  gap;   // NOPs between the producer of x2 and the BEQ (RAW distance = gap+1)
  reg [7:0] cnt = 0;
  wire [3:0] g = {2'b0, gap};
  function [31:0] word(input [4:0] k, input [3:0] g, input [11:0] a, input [11:0] b);
    begin
      if (k == 0) word = {a, 5'd0, 3'b000, 5'd1, 7'h13};          // addi x1,x0,i1
      else if (k == 1) word = {b, 5'd0, 3'b000, 5'd2, 7'h13};     // addi x2,x0,i2
      else if (k < 2 + g) word = 32'h00000013;                     // nop gap
      else if (k == 2 + g) word = 32'h00208663;                    // beq x1,x2,+12
      else if (k == 3 + g) word = 32'h00700293;                    // addi x5,x0,7
      else if (k == 4 + g) word = 32'h00800313;                    // addi x6,x0,8
      else if (k == 5 + g) word = 32'h006283B3;                    // add x7,x5,x6
      else if (k == 6 + g) word = 32'h00702023;                    // sw x7,0(x0)
      else word = 32'h00000013;
    end
  endfunction
  wire [4:0] nw = 5'd7 + g;
  wire eq = (i1 == i2);
`ifdef NEG
  wire [31:0] exp = eq ? 32'd1 : 32'd16;   // negative control: wrong in BOTH branch outcomes, must FAIL
`else
  wire [31:0] exp = eq ? 32'd0 : 32'd15;
`endif

  wire rst = (cnt < 2);
  wire [31:0] mem_i_pc, mem_d_addr, mem_d_wdata; wire mem_i_rd, mem_d_rd; wire [3:0] mem_d_wr; wire [10:0] mem_d_tag;
  reg i_valid = 0; reg [31:0] i_inst = 0; reg d_ack = 0; reg [10:0] d_rtag = 0;
  wire [31:0] pc_word = word(mem_i_pc[6:2], g, i1, i2);
  riscv_core #(.SUPPORT_MULDIV(1), .SUPPORT_SUPER(0), .SUPPORT_MMU(0)) dut(
    .clk_i(clk), .rst_i(rst),
    .mem_d_data_rd_i(32'd0), .mem_d_accept_i(1'b1), .mem_d_ack_i(d_ack), .mem_d_error_i(1'b0), .mem_d_resp_tag_i(d_rtag),
    .mem_i_accept_i(1'b1), .mem_i_valid_i(i_valid), .mem_i_error_i(1'b0), .mem_i_inst_i(i_inst),
    .intr_i(1'b0), .reset_vector_i(32'h0), .cpu_id_i(32'h0),
    .mem_d_addr_o(mem_d_addr), .mem_d_data_wr_o(mem_d_wdata), .mem_d_rd_o(mem_d_rd), .mem_d_wr_o(mem_d_wr),
    .mem_d_cacheable_o(), .mem_d_req_tag_o(mem_d_tag), .mem_d_invalidate_o(), .mem_d_writeback_o(), .mem_d_flush_o(),
    .mem_i_rd_o(mem_i_rd), .mem_i_flush_o(), .mem_i_invalidate_o(), .mem_i_pc_o(mem_i_pc));
  reg got = 0; reg [31:0] res = 0;
  always @(posedge clk) begin
    cnt <= (cnt == 8'hFF) ? cnt : cnt + 1;
    i_valid <= mem_i_rd; i_inst <= pc_word;
    d_ack <= (mem_d_rd || mem_d_wr != 0); d_rtag <= mem_d_tag;
    if (!rst && mem_d_wr == 4'b1111 && mem_d_addr == 32'd0 && !got) begin got <= 1; res <= mem_d_wdata; end
  end
  always @* if (cnt == 8'd40) assert (got && res == exp);
endmodule
