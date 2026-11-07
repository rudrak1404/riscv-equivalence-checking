"""Build a minimally patched copy of DUT-B in build/jasonlin_fixed/ to confirm root causes of D1-D3.

If the patched core matches the golden model on every program where the original fails, the catalogued
divergences fully explain B's behaviour (on the tested space). The original sources are never modified.

  F1 (D1)  Registers.v : never write x0.
  F2 (D2)  CPU.v       : PC mux selects the branch target only when the branch is taken (PC_Branch_Select).
  F3 (D3)  CPU.v       : stall a BEQ in ID while an older in-flight instruction (ID/EX or EX/MEM) will write
                         one of its source registers; MEM/WB needs no stall (regfile writes on negedge).
  F4 (D6)  CPU.v,IF_ID.v: a BEQ must not resolve while the front end is stalled, and IF/ID must hold pc_o/pcIm_o
                         together with inst_o on a stall (otherwise a stalled BEQ loses its redirect or computes
                         its target from the NEXT instruction's PC/offset).
"""
import os, shutil, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "jasonlin_cpu", "src")
DST = os.path.join(ROOT, "build", "jasonlin_fixed")


def patch(path, old, new, count=1):
    s = open(path, newline="").read().replace("\r\n", "\n")  # upstream files mix CRLF/LF; normalise the copy
    n = s.count(old)
    if n != count:
        sys.exit(f"PATCH FAILED in {os.path.basename(path)}: expected {count} match(es), found {n}:\n{old}")
    open(path, "w", newline="").write(s.replace(old, new))


def build(fixes=("F1", "F2", "F3", "F4"), dst=DST):
    """Copy B to dst and apply the given fixes. Default: all fixes into build/jasonlin_fixed."""
    if os.path.exists(dst):
        shutil.rmtree(dst)
    shutil.copytree(SRC, dst)
    DST_ = dst
    cpu, regs = os.path.join(DST_, "CPU.v"), os.path.join(DST_, "Registers.v")
    if "F1" in fixes:
        patch(regs, "        if(RegWrite_i)begin", "        if(RegWrite_i && RDaddr_i != 5'd0)begin  // F1")
    if "F2" in fixes:
        patch(cpu, "    .select_i   (isBranch),", "    .select_i   (PC_Branch_Select),  // F2")
    if "F3" in fixes:
        # branch RAW stall: producer still in ID/EX or EX/MEM
        patch(cpu, "assign PC_Branch_Select = RegEqual & isBranch;",
              "wire [4:0] br_rs1 = IF_ID_inst_o[19:15], br_rs2 = IF_ID_inst_o[24:20];\n"
              "wire br_stall = isBranch & (\n"
              "    (ID_EX_RegWrite_o  && ID_EX_RegDst_o  != 5'd0 && (ID_EX_RegDst_o  == br_rs1 || ID_EX_RegDst_o  == br_rs2)) ||\n"
              "    (EX_MEM_RegWrite_o && EX_MEM_RDaddr_o != 5'd0 && (EX_MEM_RDaddr_o == br_rs1 || EX_MEM_RDaddr_o == br_rs2)));\n"
              "wire stall_all = HazradDetect_Hazard_o | br_stall;\n"
              "assign PC_Branch_Select = RegEqual & isBranch & ~br_stall;")
        # use the combined stall wherever the load-use hazard stalls the front end
        patch(cpu, "    .hazardpc_i (HazradDetect_Hazard_o),", "    .hazardpc_i (stall_all),  // F3")
        patch(cpu, "    .hazard_i   (HazradDetect_Hazard_o),", "    .hazard_i   (stall_all),  // F3")
        patch(cpu, "    .Hazard_i   (HazradDetect_Hazard_o), ", "    .Hazard_i   (stall_all),  // F3 ")
    if "F4" in fixes:
        if "F3" not in fixes:
            sys.exit("F4 builds on F3 (needs stall_all)")
        # a branch must not resolve while the front end is stalled (PC is held, so the redirect is lost and
        # the IF/ID flush then deletes the branch itself)
        patch(cpu, "assign PC_Branch_Select = RegEqual & isBranch & ~br_stall;",
              "assign PC_Branch_Select = RegEqual & isBranch & ~stall_all;  // F4")
        # IF/ID must hold the whole entry while stalled, not just the instruction word
        ifid = os.path.join(DST_, "IF_ID.v")
        patch(ifid, "\telse if(hazard_i) begin\n\t\tpc_o <= pc_i;\n\t\tinst_o <= inst_o;\n\t\tpcIm_o <= pcIm_i;",
              "\telse if(hazard_i) begin  // F4\n\t\tpc_o <= pc_o;\n\t\tinst_o <= inst_o;\n\t\tpcIm_o <= pcIm_o;")
    return DST_


if __name__ == "__main__":
    # usage: make_fixed_B.py [--out DIR] [F1 F2 F3 F4]
    a = sys.argv[1:]
    out = DST
    if "--out" in a:
        k = a.index("--out"); out = a[k + 1]; del a[k:k + 2]
    print(build(tuple(a) or ("F1", "F2", "F3", "F4"), out))
