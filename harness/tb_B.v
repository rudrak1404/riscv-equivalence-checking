`timescale 1ns/10ps
// L1 harness for DUT-B (jasonlin CPU). Mirrors the vendor testbench load protocol:
// 0xFE, program bytes (MSB first, 4 per word), 0xFF. +prog=<hex> +nwords=N +cycles=M +out=<file>
module tb_B;
reg clk = 1, reset = 0;
always #5 clk = ~clk;
reg [7:0] instr_i = 0;
reg [7:0] stream [0:511];
reg [31:0] pw [0:255];
integer counter = 0, k, f, nw, cycles, total; reg [1023:0] pf, of;
wire [7:0] value_o; wire is_positive; wire [2:0] egg;
CPU dut(.clk_i(clk),.DataOrReg(1'b1),.address(5'd0),.instr_i(instr_i),.reset(reset),.vout_addr(2'b00),
        .value_o(value_o),.is_positive(is_positive),.easter_egg(egg));
initial begin
  for (k=0;k<512;k=k+1) stream[k] = 0;
  if (!$value$plusargs("prog=%s", pf)) $finish;
  if (!$value$plusargs("out=%s", of)) of = "out_B.txt";
  if (!$value$plusargs("nwords=%d", nw)) nw = 16;
  if (!$value$plusargs("cycles=%d", cycles)) cycles = 400;
  $readmemh(pf, pw);
  stream[0] = 8'hFE;
  for (k=0;k<nw;k=k+1) begin
    stream[1+4*k]   = pw[k][31:24]; stream[2+4*k] = pw[k][23:16];
    stream[3+4*k]   = pw[k][15:8];  stream[4+4*k] = pw[k][7:0];
  end
  stream[1+4*nw] = 8'hFF;
  total = 4*nw + 2 + cycles;
  reset = 1; #10 reset = 0;
end
always @(posedge clk) begin
  #2.5 instr_i = (counter < 4*nw+2) ? stream[counter] : 8'h00;
  counter = counter + 1;
  if (counter == total) begin
    f = $fopen(of, "w");
    $fdisplay(f,"r %0d %08x",0, dut.Registers.register[0]);
    $fdisplay(f,"r %0d %08x",1, dut.Registers.register[1]);
    $fdisplay(f,"r %0d %08x",2, dut.Registers.register[2]);
    $fdisplay(f,"r %0d %08x",3, dut.Registers.register[3]);
    $fdisplay(f,"r %0d %08x",4, dut.Registers.register[4]);
    $fdisplay(f,"r %0d %08x",5, dut.Registers.register[5]);
    $fdisplay(f,"r %0d %08x",6, dut.Registers.register[6]);
    $fdisplay(f,"r %0d %08x",7, dut.Registers.register[7]);
    $fdisplay(f,"r %0d %08x",8, dut.Registers.register[8]);
    $fdisplay(f,"r %0d %08x",9, dut.Registers.register[9]);
    $fdisplay(f,"r %0d %08x",10, dut.Registers.register[10]);
    $fdisplay(f,"r %0d %08x",11, dut.Registers.register[11]);
    $fdisplay(f,"r %0d %08x",12, dut.Registers.register[12]);
    $fdisplay(f,"r %0d %08x",13, dut.Registers.register[13]);
    $fdisplay(f,"r %0d %08x",14, dut.Registers.register[14]);
    $fdisplay(f,"r %0d %08x",15, dut.Registers.register[15]);
    $fdisplay(f,"r %0d %08x",16, dut.Registers.register[16]);
    $fdisplay(f,"r %0d %08x",17, dut.Registers.register[17]);
    $fdisplay(f,"r %0d %08x",18, dut.Registers.register[18]);
    $fdisplay(f,"r %0d %08x",19, dut.Registers.register[19]);
    $fdisplay(f,"r %0d %08x",20, dut.Registers.register[20]);
    $fdisplay(f,"r %0d %08x",21, dut.Registers.register[21]);
    $fdisplay(f,"r %0d %08x",22, dut.Registers.register[22]);
    $fdisplay(f,"r %0d %08x",23, dut.Registers.register[23]);
    $fdisplay(f,"r %0d %08x",24, dut.Registers.register[24]);
    $fdisplay(f,"r %0d %08x",25, dut.Registers.register[25]);
    $fdisplay(f,"r %0d %08x",26, dut.Registers.register[26]);
    $fdisplay(f,"r %0d %08x",27, dut.Registers.register[27]);
    $fdisplay(f,"r %0d %08x",28, dut.Registers.register[28]);
    $fdisplay(f,"r %0d %08x",29, dut.Registers.register[29]);
    $fdisplay(f,"r %0d %08x",30, dut.Registers.register[30]);
    $fdisplay(f,"r %0d %08x",31, dut.Registers.register[31]);
    $fdisplay(f,"m 0 %08x", {dut.Data_Memory.memory[3],dut.Data_Memory.memory[2],dut.Data_Memory.memory[1],dut.Data_Memory.memory[0]});
    $fdisplay(f,"m 1 %08x", {dut.Data_Memory.memory[7],dut.Data_Memory.memory[6],dut.Data_Memory.memory[5],dut.Data_Memory.memory[4]});
    $fdisplay(f,"m 2 %08x", {dut.Data_Memory.memory[11],dut.Data_Memory.memory[10],dut.Data_Memory.memory[9],dut.Data_Memory.memory[8]});
    $fdisplay(f,"m 3 %08x", {dut.Data_Memory.memory[15],dut.Data_Memory.memory[14],dut.Data_Memory.memory[13],dut.Data_Memory.memory[12]});
    $fdisplay(f,"m 4 %08x", {dut.Data_Memory.memory[19],dut.Data_Memory.memory[18],dut.Data_Memory.memory[17],dut.Data_Memory.memory[16]});
    $fdisplay(f,"m 5 %08x", {dut.Data_Memory.memory[23],dut.Data_Memory.memory[22],dut.Data_Memory.memory[21],dut.Data_Memory.memory[20]});
    $fdisplay(f,"m 6 %08x", {dut.Data_Memory.memory[27],dut.Data_Memory.memory[26],dut.Data_Memory.memory[25],dut.Data_Memory.memory[24]});
    $fdisplay(f,"m 7 %08x", {dut.Data_Memory.memory[31],dut.Data_Memory.memory[30],dut.Data_Memory.memory[29],dut.Data_Memory.memory[28]});
    $fclose(f); $finish;
  end
end
endmodule
