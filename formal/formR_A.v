// L2b: bounded formal check of DUT-A (riscv_core) with its real fetch/data handshakes.
// Same symbolic program as formB.v: addi x1,x0,i1 ; addi x2,x0,i2 ; OP x3,x1,x2 ; sw x3,0(x0) ; nops.
// Property: the word written by the sw on the data bus (addr 0) == spec(OP, sext(i1), sext(i2)) within TA cycles.
module formR_A(input clk);
  (* anyconst *) wire [11:0] i1;
  (* anyconst *) wire [11:0] i2;
  (* anyconst *) wire [2:0]  opsel;
  (* anyconst *) wire [4:0]  ra;
  (* anyconst *) wire [4:0]  rb;
  (* anyconst *) wire [4:0]  rd;
  reg [7:0] cnt = 0;
  wire rst = (cnt < 2);

  wire [31:0] w0 = {i1, 5'd0, 3'b000, ra, 7'h13};
  wire [31:0] w1 = {i2, 5'd0, 3'b000, rb, 7'h13};
  reg  [6:0] f7; reg [2:0] f3;
  always @* case (opsel)
    3'd0: begin f7 = 7'h00; f3 = 3'd0; end
    3'd1: begin f7 = 7'h20; f3 = 3'd0; end
    3'd2: begin f7 = 7'h00; f3 = 3'd7; end
    3'd3: begin f7 = 7'h00; f3 = 3'd6; end
    default: begin f7 = 7'h01; f3 = 3'd0; end
  endcase
  wire [31:0] w2 = {f7, rb, ra, f3, rd, 7'h33};
  wire [31:0] w3 = {7'd0, rd, 5'd0, 3'b010, 5'd0, 7'h23};
  always @* assume (ra != 5'd0 && rb != 5'd0 && rd != 5'd0);  // E2: no x0 destination/aliasing
`ifdef SMALLOPS
  // data abstraction for the MUL integration check: operands in [-8,7] (registers, op, timing stay symbolic)
  always @* assume ((i1[11:3] == 9'h000 || i1[11:3] == 9'h1FF) && (i2[11:3] == 9'h000 || i2[11:3] == 9'h1FF));
`endif
  always @* `ifdef NOMUL
    assume (opsel <= 3'd3);
`else
    assume (opsel <= 3'd4);
`endif

  // ---- memory models (always accept, 1-cycle response)
  wire [31:0] mem_i_pc, mem_d_addr, mem_d_wdata; wire mem_i_rd, mem_d_rd; wire [3:0] mem_d_wr; wire [10:0] mem_d_tag;
  reg i_valid = 0; reg [31:0] i_inst = 0; reg d_ack = 0; reg [10:0] d_rtag = 0;
  reg [31:0] pc_word; always @* case (mem_i_pc[31:2]) 30'd0: pc_word = w0; 30'd1: pc_word = w1; 30'd2: pc_word = w2; 30'd3: pc_word = w3; default: pc_word = 32'h00000013; endcase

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

  wire signed [31:0] s2 = {{20{i2[11]}}, i2};
  wire signed [31:0] s1 = (ra == rb) ? s2 : {{20{i1[11]}}, i1};
  reg [31:0] exp;
  always @* case (opsel)
`ifdef NEG
    3'd0: exp = s1 + s2 + 32'd1; // deliberately wrong -> must produce a counterexample
`else
    3'd0: exp = s1 + s2;
`endif
    3'd1: exp = s1 - s2;
    3'd2: exp = s1 & s2;
    3'd3: exp = s1 | s2;
`ifdef NEG
    default: exp = s1 * s2 + 32'd1; // deliberately wrong -> must produce a counterexample
`else
    default: exp = s1 * s2;
`endif
  endcase
  localparam TA = 8'd30;
  always @* if (cnt == TA) assert (got && res == exp);
endmodule
