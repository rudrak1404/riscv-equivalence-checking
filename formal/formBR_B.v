// L2c: BEQ + RAW-forwarding-into-branch template for DUT-B through its real loader. Expected: counterexamples (D2/D3).
module formBR_B();
  reg clk = 0;
  always @($global_clock) clk <= !clk;   // explicit clock: one solver step = half a cycle, so B's negedge
                                         // register-file write is modelled exactly (flow uses clk2fflogic)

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

  wire reset = (cnt < 2);
  wire [7:0] k = cnt - 8'd2;
  wire [7:0] kb = k - 8'd1;
  wire [31:0] cw = word(kb[6:2], g, i1, i2);
  reg [7:0] instr_i;
  always @* begin
    instr_i = 8'h00;
    if (cnt >= 2) begin
      if (k == 0) instr_i = 8'hFE;
      else if (kb < {nw, 2'b00}) instr_i = cw >> (8*(3-(kb&3)));
      else if (kb == {nw, 2'b00}) instr_i = 8'hFF;
    end
  end
  wire [31:0] w0 = word(0,g,i1,i2), w1 = word(1,g,i1,i2);
  always @* assume (w0[31:24] < 8'hFE && w0[7:0] < 8'hFE && w1[31:24] < 8'hFE && w1[7:0] < 8'hFE);
`ifdef EQ_FAR
  always @* assume (i1 == i2 && gap >= 2'd2);   // taken branch, operands settled: expected PASS
`endif
`ifdef EQ_NEAR
  always @* assume (i1 == i2 && gap <= 2'd1);   // taken branch, producer at distance 1-2: expected FAIL (D3)
`endif
`ifdef NE_ONLY
  always @* assume (i1 != i2);                  // not-taken branch: expected FAIL (D2)
`endif
  localparam T = 8'd64;
  wire reading = (cnt >= T) && (cnt < T + 4);
  wire [1:0] vsel = cnt - T;
  wire [7:0] value_o; wire is_pos; wire [2:0] egg;
  CPU dut(.clk_i(clk), .DataOrReg(1'b0), .address(5'd0), .instr_i(instr_i), .reset(reset),
          .vout_addr(vsel), .value_o(value_o), .is_positive(is_pos), .easter_egg(egg));
  reg [31:0] res = 0;
  always @(posedge clk) begin
    cnt <= (cnt == 8'hFF) ? cnt : cnt + 1;
    if (reading) res[8*vsel +: 8] <= value_o;
  end
  always @* if (cnt == T + 4) assert (res == exp);
endmodule
