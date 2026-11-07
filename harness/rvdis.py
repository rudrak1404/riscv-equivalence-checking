import sys
def dis(i):
    op=i&0x7f; rd=(i>>7)&31; f3=(i>>12)&7; a=(i>>15)&31; b=(i>>20)&31; f7=i>>25
    sx=lambda v,n:v-(1<<n) if v>>(n-1) else v
    if op==0x33:
        n={(0,0):'add',(0x20,0):'sub',(1,0):'mul',(0,6):'or',(0,7):'and'}.get((f7,f3),'r?')
        return f"{n} x{rd},x{a},x{b}"
    if op==0x13: return "nop" if i==0x13 else f"addi x{rd},x{a},{sx(i>>20,12)}"
    if op==0x03: return f"lw x{rd},{sx(i>>20,12)}(x{a})"
    if op==0x23: return f"sw x{b},{sx(((i>>25)<<5)|rd,12)}(x{a})"
    if op==0x63:
        o=sx(((i>>31)<<12)|(((i>>7)&1)<<11)|(((i>>25)&0x3f)<<5)|(((i>>8)&0xf)<<1),13); return f"beq x{a},x{b},{o}"
    return "?"
if __name__=="__main__":
    sys.path.insert(0,'harness'); import gen_prog
    for k,w in enumerate(gen_prog.gen(int(sys.argv[1]))): print(k,dis(w))
