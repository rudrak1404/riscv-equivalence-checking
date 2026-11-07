"""L0: golden ISA model + encoder for ISA_COMMON = {ADD SUB AND OR MUL ADDI LW SW BEQ}.

State: 32 regs (x0 hard-wired 0), byte memory window DMEM_BYTES, PC. No traps; programs are
loop-free (forward branches only) so execution terminates when PC runs past the program.
"""
M32 = 0xFFFFFFFF
DMEM_BYTES = 32  # common window supported by both cores (jasonlin has 32 B)


def sx(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v


# ---------------------------------------------------------------- encoders
def r_type(f7, rs2, rs1, f3, rd, op=0x33):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def ADD(rd, a, b): return r_type(0x00, b, a, 0, rd)
def SUB(rd, a, b): return r_type(0x20, b, a, 0, rd)
def AND(rd, a, b): return r_type(0x00, b, a, 7, rd)
def OR(rd, a, b): return r_type(0x00, b, a, 6, rd)
def MUL(rd, a, b): return r_type(0x01, b, a, 0, rd)


def ADDI(rd, a, imm): return ((imm & 0xFFF) << 20) | (a << 15) | (0 << 12) | (rd << 7) | 0x13
def LW(rd, a, imm): return ((imm & 0xFFF) << 20) | (a << 15) | (2 << 12) | (rd << 7) | 0x03


def SW(b, a, imm):  # sw rs2=b, imm(rs1=a)
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (b << 20) | (a << 15) | (2 << 12) | ((imm & 0x1F) << 7) | 0x23


def BEQ(a, b, off):  # off in bytes, even
    o = off & 0x1FFF
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3F) << 25) | (b << 20) | (a << 15) | \
           (0 << 12) | (((o >> 1) & 0xF) << 8) | (((o >> 11) & 1) << 7) | 0x63


NOP = ADDI(0, 0, 0)


# ---------------------------------------------------------------- executor
def run(prog, regs0=None, mem0=None, max_steps=10000):
    regs = list(regs0) if regs0 else [0] * 32
    mem = bytearray(mem0) if mem0 else bytearray(DMEM_BYTES)
    pc, steps = 0, 0
    n = len(prog)
    while 0 <= pc < 4 * n and steps < max_steps:
        steps += 1
        i = prog[pc >> 2]
        op, rd = i & 0x7F, (i >> 7) & 0x1F
        f3, rs1, rs2, f7 = (i >> 12) & 7, (i >> 15) & 0x1F, (i >> 20) & 0x1F, i >> 25
        a, b = regs[rs1], regs[rs2]
        npc = pc + 4
        w = None
        if op == 0x33:
            if f7 == 0x20 and f3 == 0: w = (a - b) & M32
            elif f7 == 0x01 and f3 == 0: w = (a * b) & M32
            elif f7 == 0 and f3 == 0: w = (a + b) & M32
            elif f7 == 0 and f3 == 6: w = a | b
            elif f7 == 0 and f3 == 7: w = a & b
            else: raise ValueError("unsupported R %08x" % i)
        elif op == 0x13 and f3 == 0:
            w = (a + sx(i >> 20, 12)) & M32
        elif op == 0x03 and f3 == 2:
            ad = (a + sx(i >> 20, 12)) & M32
            assert ad % 4 == 0 and ad + 4 <= DMEM_BYTES, "lw out of window %x" % ad
            w = int.from_bytes(mem[ad:ad + 4], "little")
        elif op == 0x23 and f3 == 2:
            ad = (a + sx(((i >> 25) << 5) | ((i >> 7) & 0x1F), 12)) & M32
            assert ad % 4 == 0 and ad + 4 <= DMEM_BYTES, "sw out of window %x" % ad
            mem[ad:ad + 4] = b.to_bytes(4, "little")
        elif op == 0x63 and f3 == 0:
            off = sx(((i >> 31) << 12) | (((i >> 7) & 1) << 11) | (((i >> 25) & 0x3F) << 5) | (((i >> 8) & 0xF) << 1), 13)
            if a == b: npc = pc + off
        else:
            raise ValueError("unsupported %08x" % i)
        if w is not None and rd != 0:
            regs[rd] = w
        regs[0] = 0
        pc = npc
    return regs, bytes(mem)
