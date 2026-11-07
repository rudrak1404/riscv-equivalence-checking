"""Generate formal wrappers (A and B) from one program template description.

A template is: symbolic decls (anyconst), assumptions, a program as a Verilog function word(k) of the
instruction index, the spec value `exp` expected in data-memory word 0 at the end, and a negative-control
variant of exp (used with -DNEG, must FAIL).

DUT-A wrapper: real riscv_core fetch/data handshakes, 1-cycle always-accept memories, 8-word data RAM,
observation = first full-word store to address 0.
DUT-B wrapper: real serial loader (0xFE, bytes MSB-first, 0xFF), observation = dmem word 0 read through the
existing DataOrReg/address/vout_addr port after T cycles.

usage: python gen_templates.py   -> writes formal/formT_<name>_{A,B}.v and formal/run_formT.sh
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))

TEMPLATES = {
    # load/store path + load-use hazard: addi xa,i1; sw xa,off; lw xb,off; gap nops; add xd,xb,xb; sw xd,0
    "LU": dict(
        decls="""
  (* anyconst *) wire [11:0] i1;
  (* anyconst *) wire [4:0]  ra;
  (* anyconst *) wire [4:0]  rb;
  (* anyconst *) wire [4:0]  rd;
  (* anyconst *) wire [2:0]  offw;   // store/load word offset 1..7 (byte offset 4..28)
  (* anyconst *) wire [1:0]  gap;    // nops between lw and its use (0 = load-use hazard)
""",
        assumes="""
  always @* assume (ra != 0 && rb != 0 && rd != 0 && offw != 0 && gap <= 2'd2);
""",
        nw_max=9,
        word="""
  function [31:0] word(input [4:0] k);
    reg [11:0] off; reg [3:0] g;
    begin
      off = {7'd0, offw, 2'b00}; g = {2'b0, gap};
      if (k == 0) word = {i1, 5'd0, 3'b000, ra, 7'h13};                           // addi xa,x0,i1
      else if (k == 1) word = {off[11:5], ra, 5'd0, 3'b010, off[4:0], 7'h23};     // sw xa,off(x0)
      else if (k == 2) word = {off, 5'd0, 3'b010, rb, 7'h03};                     // lw xb,off(x0)
      else if (k < 3 + g) word = 32'h00000013;                                    // gap nops
      else if (k == 3 + g) word = {7'h00, rb, rb, 3'b000, rd, 7'h33};             // add xd,xb,xb
      else if (k == 4 + g) word = {7'd0, rd, 5'd0, 3'b010, 5'd0, 7'h23};          // sw xd,0(x0)
      else word = 32'h00000013;
    end
  endfunction
  wire [4:0] nw = 5'd5 + {3'b0, gap};
""",
        exp="{{19{i1[11]}}, i1, 1'b0}",          # 2 * sext(i1)
        exp_neg="{{19{i1[11]}}, i1, 1'b0} + 32'd1",
    ),
    # x0 must stay zero: addi x0,x0,i1; gap nops; add xd,x0,x0; sw xd,0
    # (gap matters: a read issued before the x0 write retires sees the old 0, because forwarding excludes rd==0)
    "X0": dict(
        decls="""
  (* anyconst *) wire [11:0] i1;
  (* anyconst *) wire [4:0]  rd;
  (* anyconst *) wire [1:0]  gap;    // nops between the x0 write and the x0 read
""",
        assumes="""
  always @* assume (rd != 0);
""",
        nw_max=6,
        word="""
  function [31:0] word(input [4:0] k);
    reg [3:0] g;
    begin
      g = {2'b0, gap};
      if (k == 0) word = {i1, 5'd0, 3'b000, 5'd0, 7'h13};                         // addi x0,x0,i1
      else if (k < 1 + g) word = 32'h00000013;                                    // gap nops
      else if (k == 1 + g) word = {7'h00, 5'd0, 5'd0, 3'b000, rd, 7'h33};         // add xd,x0,x0
      else if (k == 2 + g) word = {7'd0, rd, 5'd0, 3'b010, 5'd0, 7'h23};          // sw xd,0(x0)
      else word = 32'h00000013;
    end
  endfunction
  wire [4:0] nw = 5'd3 + {3'b0, gap};
""",
        exp="32'd0",
        exp_neg="32'd1",
    ),
}

B_CLK = """  reg clk = 0;
  always @($global_clock) clk <= !clk;   // half-cycle steps: exact model of B's negedge register file (clk2fflogic)
"""

A_BODY = r"""
  reg [7:0] cnt = 0;
  wire rst = (cnt < 2);
  wire [31:0] mem_i_pc, mem_d_addr, mem_d_wdata; wire mem_i_rd, mem_d_rd; wire [3:0] mem_d_wr; wire [10:0] mem_d_tag;
  reg i_valid = 0; reg [31:0] i_inst = 0; reg d_ack = 0; reg [10:0] d_rtag = 0; reg [31:0] d_rdata = 0;
  reg [255:0] dm = 0;                       // 8-word data RAM, zero after reset (matches B's reset state)
  wire [2:0] dw = mem_d_addr[4:2];
  riscv_core #(.SUPPORT_MULDIV(1), .SUPPORT_SUPER(0), .SUPPORT_MMU(0)) dut(
    .clk_i(clk), .rst_i(rst),
    .mem_d_data_rd_i(d_rdata), .mem_d_accept_i(1'b1), .mem_d_ack_i(d_ack), .mem_d_error_i(1'b0), .mem_d_resp_tag_i(d_rtag),
    .mem_i_accept_i(1'b1), .mem_i_valid_i(i_valid), .mem_i_error_i(1'b0), .mem_i_inst_i(i_inst),
    .intr_i(1'b0), .reset_vector_i(32'h0), .cpu_id_i(32'h0),
    .mem_d_addr_o(mem_d_addr), .mem_d_data_wr_o(mem_d_wdata), .mem_d_rd_o(mem_d_rd), .mem_d_wr_o(mem_d_wr),
    .mem_d_cacheable_o(), .mem_d_req_tag_o(mem_d_tag), .mem_d_invalidate_o(), .mem_d_writeback_o(), .mem_d_flush_o(),
    .mem_i_rd_o(mem_i_rd), .mem_i_flush_o(), .mem_i_invalidate_o(), .mem_i_pc_o(mem_i_pc));
  reg got = 0; reg [31:0] res = 0;
  always @(posedge clk) begin
    cnt <= (cnt == 8'hFF) ? cnt : cnt + 1;
    i_valid <= mem_i_rd; i_inst <= (mem_i_pc[31:7] == 0) ? word(mem_i_pc[6:2]) : 32'h00000013;
    d_ack <= (mem_d_rd || mem_d_wr != 0); d_rtag <= mem_d_tag;
    if (mem_d_rd) d_rdata <= dm[32*dw +: 32];
    if (!rst && mem_d_wr != 0) begin
      if (mem_d_wr[0]) dm[32*dw +: 8]      <= mem_d_wdata[7:0];
      if (mem_d_wr[1]) dm[32*dw + 8 +: 8]  <= mem_d_wdata[15:8];
      if (mem_d_wr[2]) dm[32*dw + 16 +: 8] <= mem_d_wdata[23:16];
      if (mem_d_wr[3]) dm[32*dw + 24 +: 8] <= mem_d_wdata[31:24];
      if (mem_d_wr == 4'b1111 && mem_d_addr == 32'd0 && !got) begin got <= 1; res <= mem_d_wdata; end
    end
  end
  always @* if (cnt == TA) assert (got && res == exp);
"""

B_BODY = r"""
  reg [7:0] cnt = 0;
  wire reset = (cnt < 2);
  wire [7:0] k = cnt - 8'd2;
  wire [7:0] kb = k - 8'd1;
  wire [31:0] cw = word(kb[6:2]);
  reg [7:0] instr_i;
  always @* begin
    instr_i = 8'h00;
    if (cnt >= 2) begin
      if (k == 0) instr_i = 8'hFE;
      else if (kb < {nw, 2'b00}) instr_i = cw >> (8*(3-(kb&3)));
      else if (kb == {nw, 2'b00}) instr_i = 8'hFF;
    end
  end
  function ok_bytes(input [31:0] w);
    ok_bytes = (w[7:0] < 8'hFE) && (w[15:8] < 8'hFE) && (w[23:16] < 8'hFE) && (w[31:24] < 8'hFE);
  endfunction
  always @* assume (LOADABLE);   // E7: B's loader reserves bytes 0xFE/0xFF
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
"""


def emit(name, t):
    exp = f"""
`ifdef NEG
  wire [31:0] exp = {t['exp_neg']};   // negative control: deliberately wrong spec, must FAIL
`else
  wire [31:0] exp = {t['exp']};
`endif
"""
    ta = 3 * t["nw_max"] + 24               # A: drain budget (too short => FAIL via got, never a false PASS)
    tb = 4 * t["nw_max"] + 30               # B: loader (4 cycles/word) + pipeline drain
    hdr = f"// Generated by gen_templates.py (template {name}), do not edit by hand.\n"
    a = (hdr + f"module formT_{name}_A(input clk);\n" + t["decls"] + t["assumes"] + t["word"] + exp +
         f"  localparam [7:0] TA = 8'd{ta};\n" + A_BODY + "endmodule\n")
    # E7 must hold for every word the loader carries (incl. symbolic-register R-type words: e.g. rb=31 gives 0xFF)
    loadable = " && ".join(f"ok_bytes(word({i}))" for i in range(t["nw_max"]))
    b = (hdr + f"module formT_{name}_B();\n" + B_CLK + t["decls"] + t["assumes"] + t["word"] + exp +
         f"  localparam [7:0] T = 8'd{tb};\n" + B_BODY.replace("LOADABLE", loadable) + "endmodule\n")
    for core, src in (("A", a), ("B", b)):
        with open(os.path.join(HERE, f"formT_{name}_{core}.v"), "w", newline="\n") as f:
            f.write(src)
    return ta + 4, 2 * (tb + 6)               # B depth in half-cycle steps (clk2fflogic)


if __name__ == "__main__":
    depths = {n: emit(n, t) for n, t in TEMPLATES.items()}
    with open(os.path.join(HERE, "run_formT.sh"), "w", newline="\n") as f:
        f.write("""#!/bin/bash
# usage: run_formT.sh <template> <A|B> [solver]   env: DEFS (-DNEG negative control), BSRC (alt. B sources), TAG, TMO
D="$(cd "$(dirname "$0")/.." && pwd)"; T=$1; C=$2; S=${3:-z3}; O=$D/build/formT_${T}_${C}${DEFS// /}${TAG}
mkdir -p $D/build; ulimit -v 9000000
""")
        f.write("case \"$T$C\" in\n")
        for n, (da, db) in depths.items():
            f.write(f"  {n}A) N={da};; {n}B) N={db};;\n")
        f.write("esac\n")
        f.write("""# A is single-edge: async2sync/dffunmap is exact. B also uses negedge flops: clk2fflogic models both edges exactly.
if [ "$C" = A ]; then SRC="$D/ultraembedded_riscv/core/riscv/*.v"; INC=$D/ultraembedded_riscv/core/riscv; CLK="async2sync; dffunmap"
else INC=${BSRC:-$D/jasonlin_cpu/src}; SRC=$INC/CPU.v; CLK="clk2fflogic"; fi
yosys -q -p "read_verilog -formal $DEFS -I $INC $SRC $D/formal/formT_${T}_${C}.v; prep -top formT_${T}_${C}; flatten; $CLK; opt_clean; write_smt2 -wires $O.smt2" 2>&1 | grep -v "^$" | grep -v "Replacing memory" | head -3
timeout ${TMO:-1800} yosys-smtbmc -s $S -t $N --dump-vcd $O.vcd $O.smt2 2>&1 | tr '\\r' '\\n' | grep -E 'Status|Assert failed|rror' | tail -3
""")
    print(depths)
