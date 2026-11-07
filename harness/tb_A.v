`timescale 1ns/1ps
// L1 harness for DUT-A (ultraembedded riscv_core). +prog=<hex file> +cycles=N +out=<file>
module tb_A;
reg clk = 0, rst = 1;
always #5 clk = ~clk;
reg [31:0] imem [0:255];
reg [31:0] dmem [0:63];
wire [31:0] mem_i_pc, mem_d_addr, mem_d_wdata;
wire mem_i_rd, mem_d_rd; wire [3:0] mem_d_wr; wire [10:0] mem_d_tag;
reg i_valid = 0; reg [31:0] i_inst = 0;
reg d_ack = 0; reg [31:0] d_rdata = 0; reg [10:0] d_rtag = 0;
riscv_core #(.SUPPORT_MULDIV(1),.SUPPORT_SUPER(0),.SUPPORT_MMU(0)) dut(
  .clk_i(clk),.rst_i(rst),
  .mem_d_data_rd_i(d_rdata),.mem_d_accept_i(1'b1),.mem_d_ack_i(d_ack),.mem_d_error_i(1'b0),.mem_d_resp_tag_i(d_rtag),
  .mem_i_accept_i(1'b1),.mem_i_valid_i(i_valid),.mem_i_error_i(1'b0),.mem_i_inst_i(i_inst),
  .intr_i(1'b0),.reset_vector_i(32'h0),.cpu_id_i(32'h0),
  .mem_d_addr_o(mem_d_addr),.mem_d_data_wr_o(mem_d_wdata),.mem_d_rd_o(mem_d_rd),.mem_d_wr_o(mem_d_wr),
  .mem_d_cacheable_o(),.mem_d_req_tag_o(mem_d_tag),.mem_d_invalidate_o(),.mem_d_writeback_o(),.mem_d_flush_o(),
  .mem_i_rd_o(mem_i_rd),.mem_i_flush_o(),.mem_i_invalidate_o(),.mem_i_pc_o(mem_i_pc));
// 1-cycle latency memories, always accept
always @(posedge clk) begin
  i_valid <= mem_i_rd;
  i_inst  <= (mem_i_pc[31:10] == 0) ? imem[mem_i_pc[9:2]] : 32'h00000013;
  d_ack   <= 0;
  if (mem_d_rd) begin d_ack <= 1; d_rdata <= dmem[mem_d_addr[7:2]]; d_rtag <= mem_d_tag; end
  if (mem_d_wr != 0) begin
    d_ack <= 1; d_rtag <= mem_d_tag;
    if (mem_d_wr[0]) dmem[mem_d_addr[7:2]][7:0]   <= mem_d_wdata[7:0];
    if (mem_d_wr[1]) dmem[mem_d_addr[7:2]][15:8]  <= mem_d_wdata[15:8];
    if (mem_d_wr[2]) dmem[mem_d_addr[7:2]][23:16] <= mem_d_wdata[23:16];
    if (mem_d_wr[3]) dmem[mem_d_addr[7:2]][31:24] <= mem_d_wdata[31:24];
  end
end
reg trace = 0;
always @(posedge clk) if (trace && !rst && (mem_d_rd || mem_d_wr!=0 || d_ack)) $display("%0t pc=%h rd=%b wr=%b addr=%h wd=%h tag=%h | ack=%b rdata=%h rtag=%h", $time, mem_i_pc, mem_d_rd, mem_d_wr, mem_d_addr, mem_d_wdata, mem_d_tag, d_ack, d_rdata, d_rtag);
integer k, f, cycles; reg [1023:0] pf, of;
initial begin
  for (k=0;k<256;k=k+1) imem[k] = 32'h00000013;
  for (k=0;k<64;k=k+1) dmem[k] = 0;
  if (!$value$plusargs("prog=%s", pf)) $finish;
  if (!$value$plusargs("out=%s", of)) of = "out_A.txt";
  if (!$value$plusargs("cycles=%d", cycles)) cycles = 400;
  if ($test$plusargs("trace")) trace = 1;
  $readmemh(pf, imem);
  repeat (4) @(posedge clk);
  rst <= 0;
  repeat (cycles) @(posedge clk);
  f = $fopen(of, "w");
  $fdisplay(f, "r 0 00000000");
    $fdisplay(f,"r %0d %08x",1, dut.u_issue.u_regfile.REGFILE.reg_r1_q);
    $fdisplay(f,"r %0d %08x",2, dut.u_issue.u_regfile.REGFILE.reg_r2_q);
    $fdisplay(f,"r %0d %08x",3, dut.u_issue.u_regfile.REGFILE.reg_r3_q);
    $fdisplay(f,"r %0d %08x",4, dut.u_issue.u_regfile.REGFILE.reg_r4_q);
    $fdisplay(f,"r %0d %08x",5, dut.u_issue.u_regfile.REGFILE.reg_r5_q);
    $fdisplay(f,"r %0d %08x",6, dut.u_issue.u_regfile.REGFILE.reg_r6_q);
    $fdisplay(f,"r %0d %08x",7, dut.u_issue.u_regfile.REGFILE.reg_r7_q);
    $fdisplay(f,"r %0d %08x",8, dut.u_issue.u_regfile.REGFILE.reg_r8_q);
    $fdisplay(f,"r %0d %08x",9, dut.u_issue.u_regfile.REGFILE.reg_r9_q);
    $fdisplay(f,"r %0d %08x",10, dut.u_issue.u_regfile.REGFILE.reg_r10_q);
    $fdisplay(f,"r %0d %08x",11, dut.u_issue.u_regfile.REGFILE.reg_r11_q);
    $fdisplay(f,"r %0d %08x",12, dut.u_issue.u_regfile.REGFILE.reg_r12_q);
    $fdisplay(f,"r %0d %08x",13, dut.u_issue.u_regfile.REGFILE.reg_r13_q);
    $fdisplay(f,"r %0d %08x",14, dut.u_issue.u_regfile.REGFILE.reg_r14_q);
    $fdisplay(f,"r %0d %08x",15, dut.u_issue.u_regfile.REGFILE.reg_r15_q);
    $fdisplay(f,"r %0d %08x",16, dut.u_issue.u_regfile.REGFILE.reg_r16_q);
    $fdisplay(f,"r %0d %08x",17, dut.u_issue.u_regfile.REGFILE.reg_r17_q);
    $fdisplay(f,"r %0d %08x",18, dut.u_issue.u_regfile.REGFILE.reg_r18_q);
    $fdisplay(f,"r %0d %08x",19, dut.u_issue.u_regfile.REGFILE.reg_r19_q);
    $fdisplay(f,"r %0d %08x",20, dut.u_issue.u_regfile.REGFILE.reg_r20_q);
    $fdisplay(f,"r %0d %08x",21, dut.u_issue.u_regfile.REGFILE.reg_r21_q);
    $fdisplay(f,"r %0d %08x",22, dut.u_issue.u_regfile.REGFILE.reg_r22_q);
    $fdisplay(f,"r %0d %08x",23, dut.u_issue.u_regfile.REGFILE.reg_r23_q);
    $fdisplay(f,"r %0d %08x",24, dut.u_issue.u_regfile.REGFILE.reg_r24_q);
    $fdisplay(f,"r %0d %08x",25, dut.u_issue.u_regfile.REGFILE.reg_r25_q);
    $fdisplay(f,"r %0d %08x",26, dut.u_issue.u_regfile.REGFILE.reg_r26_q);
    $fdisplay(f,"r %0d %08x",27, dut.u_issue.u_regfile.REGFILE.reg_r27_q);
    $fdisplay(f,"r %0d %08x",28, dut.u_issue.u_regfile.REGFILE.reg_r28_q);
    $fdisplay(f,"r %0d %08x",29, dut.u_issue.u_regfile.REGFILE.reg_r29_q);
    $fdisplay(f,"r %0d %08x",30, dut.u_issue.u_regfile.REGFILE.reg_r30_q);
    $fdisplay(f,"r %0d %08x",31, dut.u_issue.u_regfile.REGFILE.reg_r31_q);
  for (k=0;k<8;k=k+1) $fdisplay(f, "m %0d %08x", k, dmem[k]);
  $fclose(f); $finish;
end
endmodule
