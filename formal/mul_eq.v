// L2a: MUL equivalence for all 32-bit operand pairs: A's pipelined riscv_multiplier (MUL, low 32 bits)
// vs B's ALU in MUL mode (ALUCtrl=3'b110). A: operands presented in cycle 1, result after the 1st clock edge pair (2-stage).
module mul_eq(input clk);
  (* anyconst *) wire [31:0] a;
  (* anyconst *) wire [31:0] b;
  reg [3:0] cnt = 0;
  wire rst = (cnt < 1);
  wire [31:0] wb; wire [31:0] pb; wire zb;
  riscv_multiplier A(.clk_i(clk), .rst_i(rst), .opcode_valid_i(cnt == 1), .opcode_opcode_i(32'h02000033),
                     .opcode_pc_i(32'd0), .opcode_invalid_i(1'b0), .opcode_rd_idx_i(5'd3), .opcode_ra_idx_i(5'd1), .opcode_rb_idx_i(5'd2),
                     .opcode_ra_operand_i(a), .opcode_rb_operand_i(b), .hold_i(1'b0), .writeback_value_o(wb));
  ALU B(.data1_i(a), .data2_i(b), .ALUCtrl_i(3'b110), .data_o(pb), .Zero_o(zb));
  always @(posedge clk) cnt <= (cnt == 4'hF) ? cnt : cnt + 1;
`ifdef NEG
  always @* if (cnt == 4'd3) assert (wb == pb + 32'd1);   // negative control: must FAIL
`else
  always @* if (cnt == 4'd3) assert (wb == pb);
`endif
endmodule
