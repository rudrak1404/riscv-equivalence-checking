import os,sys
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0,R+'/harness'); sys.path.insert(0,R+'/golden')
from run_cosim import *; from rv_model import *
p=[ADDI(1,0,5),ADDI(2,0,7),ADD(3,1,2),MUL(4,3,2),SW(4,0,0),LW(5,0,0),SUB(6,5,1)]+[NOP]*8
print(spec_state(p)[0][:8]); print(sim("A",p,"smoke")[0][:8]); print(sim("B",p,"smoke")[0][:8]); print(check(p,"smoke"))
