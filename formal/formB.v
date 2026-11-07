// L2b: bounded formal check of DUT-B pipeline through its REAL serial loader (no abstraction of the fetch path).
// Symbolic program: addi x1,x0,i1 ; addi x2,x0,i2 ; OP x3,x1,x2 ; sw x3,0(x0) ; nops.
// Property: after drain, dmem word 0 == spec(OP, sext(i1), sext(i2)).
module formB();
  reg clk = 0;
  always @($global_clock) clk <= !clk;   // explicit clock: one solver step = half a cycle, so B's negedge
                                         // register-file write is modelled exactly (flow uses clk2fflogic)
  (* anyconst *) wire [11:0] i1;
  (* anyconst *) wire [11:0] i2;
  (* anyconst *) wire [2:0]  opsel;

  reg [7:0] cnt = 0;
  wire reset = (cnt < 2);

  // ---- program words
  wire [31:0] w0 = {i1, 5'd0, 3'b000, 5'd1, 7'h13};
  wire [31:0] w1 = {i2, 5'd0, 3'b000, 5'd2, 7'h13};
  reg  [6:0] f7; reg [2:0] f3;
  always @* case (opsel)
    3'd0: begin f7 = 7'h00; f3 = 3'd0; end // ADD
    3'd1: begin f7 = 7'h20; f3 = 3'd0; end // SUB
    3'd2: begin f7 = 7'h00; f3 = 3'd7; end // AND
    3'd3: begin f7 = 7'h00; f3 = 3'd6; end // OR
    default: begin f7 = 7'h01; f3 = 3'd0; end // MUL
  endcase
  wire [31:0] w2 = {f7, 5'd2, 5'd1, f3, 5'd3, 7'h33};
  wire [31:0] w3 = {7'd0, 5'd3, 5'd0, 3'b010, 5'd0, 7'h23};

  function ok_bytes(input [31:0] w);
    ok_bytes = (w[7:0] < 8'hFE) && (w[15:8] < 8'hFE) && (w[23:16] < 8'hFE) && (w[31:24] < 8'hFE);
  endfunction
  always @* begin
    `ifdef NOMUL
    assume (opsel <= 3'd3);
`else
    assume (opsel <= 3'd4);
`endif
    assume (ok_bytes(w0) && ok_bytes(w1) && ok_bytes(w2) && ok_bytes(w3));  // E7
  end

  // ---- loader stream, indexed by (cnt-2)
  wire [7:0] k = cnt - 8'd2;
  reg [7:0] instr_i;
  always @* begin
    instr_i = 8'h00;
    if (cnt >= 2) begin
      if (k == 0) instr_i = 8'hFE;
      else if (k >= 1 && k <= 16) begin
        case ((k-1) >> 2)
          0: instr_i = w0 >> (8*(3-((k-1)&3)));
          1: instr_i = w1 >> (8*(3-((k-1)&3)));
          2: instr_i = w2 >> (8*(3-((k-1)&3)));
          3: instr_i = w3 >> (8*(3-((k-1)&3)));
        endcase
      end
      else if (k == 17) instr_i = 8'hFF;
    end
  end

  // ---- readout: after T cycles read dmem word0 through DataOrReg=0, address=0, vout_addr sweep
  localparam T = 8'd38;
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

  // ---- spec
  wire signed [31:0] s1 = {{20{i1[11]}}, i1}, s2 = {{20{i2[11]}}, i2};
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
`ifdef SANITY_CONST
  reg [11:0] i1_q = 0; reg seen = 0;
  always @(posedge clk) begin i1_q <= i1; seen <= 1; end
  always @* if (seen) assert (i1 == i1_q);   // sanity: must PASS (anyconst really is constant over time)
`elsif SANITY_ANYCONST
  always @* assert (i1 == 12'd0);   // sanity: must FAIL with i1 != 0 (proves anyconst is free, not zero-initialised)
`else
  always @* if (cnt == T + 4) assert (res == exp);
`endif
endmodule
