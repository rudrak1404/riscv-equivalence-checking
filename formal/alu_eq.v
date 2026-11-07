// L2a: leaf-level exhaustive equivalence of the two ALUs on the common ops {ADD,SUB,AND,OR}.
// A = ultraembedded riscv_alu (alu_op_i, 4b), B = jasonlin ALU (ALUCtrl_i, 3b).
module alu_eq(input [31:0] a, input [31:0] b, input [1:0] sel, output ok);
  reg [3:0] opA; reg [2:0] opB;
  always @* case (sel)
    2'd0: begin opA = 4'b0100; opB = 3'b001; end // ADD
    2'd1: begin opA = 4'b0110; opB = 3'b010; end // SUB
    2'd2: begin opA = 4'b0111; opB = 3'b011; end // AND
    2'd3: begin opA = 4'b1000; `ifdef NEG opB = 3'b101; `else opB = 3'b100; `endif end // OR (NEG: deliberately wrong -> must fail)
  endcase
  wire [31:0] pa, pb; wire zb;
  riscv_alu  A(.alu_op_i(opA), .alu_a_i(a), .alu_b_i(b), .alu_p_o(pa));
  ALU        B(.data1_i(a), .data2_i(b), .ALUCtrl_i(opB), .data_o(pb), .Zero_o(zb));
  assign ok = (pa == pb);
endmodule
