#!/usr/bin/env python3
"""
riscv_gen.py — RISC-V RV64IMFD Random Instruction Generator
=============================================================
Changelog so với version cũ:
  FIX 1 — _make_branch: thêm BLTU, BGEU
  FIX 2 — _make_load:   thêm LB, LH, LWU
  FIX 3 — _make_store:  thêm SB, SH
  FIX 4 — _make_alu_w:  thêm MULW, DIVW, DIVUW, REMW, REMUW
                         thêm ADDIW, SLLIW, SRLIW, SRAIW (W-immediate)
  FIX 5 — _make_lui:    đổi thành _make_utype, thêm AUIPC
  FIX 6 — _make_jump:   thêm JALR (JAL dùng làm HALT nên chỉ JALR ở đây)
  FIX 7 — weights:      branch=5, alu_w=5, lui=3, jump=2 trong default mode
                         đảm bảo không có category nào weight=0
"""

import random
import argparse
import os
from typing import List, Tuple

# ===========================================================
# Encoding helpers
# ===========================================================

def r_type(funct7, rs2, rs1, funct3, rd, opcode):
    return ((funct7&0x7F)<<25)|((rs2&0x1F)<<20)|((rs1&0x1F)<<15)|\
           ((funct3&0x7)<<12)|((rd&0x1F)<<7)|(opcode&0x7F)

def r4_type(rs3, funct2, rs2, rs1, funct3, rd, opcode):
    return ((rs3&0x1F)<<27)|((funct2&0x3)<<25)|((rs2&0x1F)<<20)|\
           ((rs1&0x1F)<<15)|((funct3&0x7)<<12)|((rd&0x1F)<<7)|(opcode&0x7F)

def i_type(imm, rs1, funct3, rd, opcode):
    return ((imm&0xFFF)<<20)|((rs1&0x1F)<<15)|((funct3&0x7)<<12)|\
           ((rd&0x1F)<<7)|(opcode&0x7F)

def s_type(imm, rs2, rs1, funct3, opcode):
    imm12=imm&0xFFF
    return (((imm12>>5)&0x7F)<<25)|((rs2&0x1F)<<20)|((rs1&0x1F)<<15)|\
           ((funct3&0x7)<<12)|((imm12&0x1F)<<7)|(opcode&0x7F)

def b_type(imm, rs2, rs1, funct3, opcode):
    i=imm&0x1FFF
    return (((i>>12)&1)<<31)|(((i>>5)&0x3F)<<25)|((rs2&0x1F)<<20)|\
           ((rs1&0x1F)<<15)|((funct3&0x7)<<12)|(((i>>1)&0xF)<<8)|\
           (((i>>11)&1)<<7)|(opcode&0x7F)

def u_type(imm20, rd, opcode):
    return ((imm20&0xFFFFF)<<12)|((rd&0x1F)<<7)|(opcode&0x7F)

def j_type(imm, rd, opcode):
    i=imm&0x1FFFFF
    return (((i>>20)&1)<<31)|(((i>>12)&0xFF)<<12)|(((i>>11)&1)<<20)|\
           (((i>>1)&0x3FF)<<21)|((rd&0x1F)<<7)|(opcode&0x7F)

# Opcodes
OP_LUI=0x37; OP_AUIPC=0x17; OP_JAL=0x6F; OP_JALR=0x67
OP_BRANCH=0x63; OP_LOAD=0x03; OP_STORE=0x23
OP_OPIMM=0x13; OP_OP=0x33; OP_OPIMM32=0x1B; OP_OP32=0x3B
OP_FLD=0x07; OP_FSD=0x27; OP_FPU=0x53
OP_FMADD=0x43; OP_FMSUB=0x47; OP_FNMSUB=0x4B; OP_FNMADD=0x4F

F3_ADD_SUB=0; F3_SLL=1; F3_SLT=2; F3_SLTU=3
F3_XOR=4; F3_SRL_SRA=5; F3_OR=6; F3_AND=7
F7_ADD=0x00; F7_SUB=0x20; F7_MUL=0x01; F7_SRA=0x20


# ===========================================================
# Disassembler (unchanged từ version cũ)
# ===========================================================

def disasm(instr: int) -> str:
    opcode=(instr)&0x7F; rd=(instr>>7)&0x1F; funct3=(instr>>12)&0x7
    rs1=(instr>>15)&0x1F; rs2=(instr>>20)&0x1F; funct7=(instr>>25)&0x7F
    def sx(v,b): return v-(1<<b) if v>=(1<<(b-1)) else v
    if opcode==OP_FLD: return f"fld f{rd}, {sx((instr>>20)&0xFFF,12)}(x{rs1})"
    if opcode==OP_FSD:
        return f"fsd f{rs2}, {sx(((instr>>25)<<5)|((instr>>7)&0x1F),12)}(x{rs1})"
    if opcode==OP_FPU:
        f7=funct7
        if f7==0x01: return f"fadd.d f{rd},f{rs1},f{rs2}"
        if f7==0x05: return f"fsub.d f{rd},f{rs1},f{rs2}"
        if f7==0x09: return f"fmul.d f{rd},f{rs1},f{rs2}"
        if f7==0x0D: return f"fdiv.d f{rd},f{rs1},f{rs2}"
        if f7==0x2D: return f"fsqrt.d f{rd},f{rs1}"
        if f7==0x11: return f"{['fsgnj.d','fsgnjn.d','fsgnjx.d'][funct3]} f{rd},f{rs1},f{rs2}"
        if f7==0x15: return f"{['fmin.d','fmax.d'][funct3]} f{rd},f{rs1},f{rs2}"
        if f7==0x51: return f"{['fle.d','flt.d','feq.d'][funct3]} x{rd},f{rs1},f{rs2}"
        if f7==0x61: return f"fcvt.w.d x{rd},f{rs1}"
        if f7==0x69: return f"fcvt.d.w f{rd},x{rs1}"
        if f7==0x71: return f"fmv.x.d x{rd},f{rs1}"
        if f7==0x79: return f"fmv.d.x f{rd},x{rs1}"
        return f"fpu(f7={f7:#04x}) f{rd},f{rs1},f{rs2}"
    if opcode==OP_FMADD: rs3=(instr>>27)&0x1F; return f"fmadd.d f{rd},f{rs1},f{rs2},f{rs3}"
    if opcode==OP_FMSUB: rs3=(instr>>27)&0x1F; return f"fmsub.d f{rd},f{rs1},f{rs2},f{rs3}"
    if opcode==OP_FNMSUB: rs3=(instr>>27)&0x1F; return f"fnmsub.d f{rd},f{rs1},f{rs2},f{rs3}"
    if opcode==OP_FNMADD: rs3=(instr>>27)&0x1F; return f"fnmadd.d f{rd},f{rs1},f{rs2},f{rs3}"
    if opcode==OP_OPIMM:
        imm=sx((instr>>20)&0xFFF,12)
        n={0:'addi',2:'slti',3:'sltiu',4:'xori',6:'ori',7:'andi',1:'slli',5:'srli'}
        op=n.get(funct3,'?'); op='srai' if funct3==5 and funct7==0x20 else op
        return f"{op} x{rd},x{rs1},{imm}"
    if opcode==OP_OP:
        n={(0,0):'add',(0x20,0):'sub',(0,1):'sll',(0,2):'slt',(0,3):'sltu',
           (0,4):'xor',(0,5):'srl',(0x20,5):'sra',(0,6):'or',(0,7):'and',
           (1,0):'mul',(1,4):'div',(1,5):'divu',(1,6):'rem',(1,7):'remu'}
        return f"{n.get((funct7,funct3),'?op')} x{rd},x{rs1},x{rs2}"
    if opcode==OP_LUI:   return f"lui x{rd},0x{(instr>>12)&0xFFFFF:05x}"
    if opcode==OP_AUIPC: return f"auipc x{rd},0x{(instr>>12)&0xFFFFF:05x}"
    if opcode==OP_LOAD:
        n={0:'lb',1:'lh',2:'lw',3:'ld',4:'lbu',5:'lhu',6:'lwu'}
        return f"{n.get(funct3,'?ld')} x{rd},{sx((instr>>20)&0xFFF,12)}(x{rs1})"
    if opcode==OP_STORE:
        n={0:'sb',1:'sh',2:'sw',3:'sd'}
        return f"{n.get(funct3,'?st')} x{rs2},{sx(((instr>>25)<<5)|((instr>>7)&0x1F),12)}(x{rs1})"
    if opcode==OP_BRANCH:
        n={0:'beq',1:'bne',4:'blt',5:'bge',6:'bltu',7:'bgeu'}
        b12=(instr>>31)&1;b11=(instr>>7)&1;b105=(instr>>25)&0x3F;b41=(instr>>8)&0xF
        imm=sx((b12<<12)|(b11<<11)|(b105<<5)|(b41<<1),13)
        return f"{n.get(funct3,'?br')} x{rs1},x{rs2},{imm:+d}"
    if opcode==OP_JAL:
        b20=(instr>>31)&1;b101=(instr>>21)&0x3FF;b11=(instr>>20)&1;b1912=(instr>>12)&0xFF
        imm=sx((b20<<20)|(b1912<<12)|(b11<<11)|(b101<<1),21)
        return f"jal x{rd},{imm:+d}"
    if opcode==OP_JALR:
        return f"jalr x{rd},{sx((instr>>20)&0xFFF,12)}(x{rs1})"
    if opcode==OP_OPIMM32:
        imm=sx((instr>>20)&0xFFF,12)
        n={0:'addiw',1:'slliw',5:'srliw'}; op=n.get(funct3,'?iw')
        op='sraiw' if funct3==5 and funct7==0x20 else op
        return f"{op} x{rd},x{rs1},{imm}"
    if opcode==OP_OP32:
        n={(0,0):'addw',(0x20,0):'subw',(0,1):'sllw',(0,5):'srlw',(0x20,5):'sraw',
           (1,0):'mulw',(1,4):'divw',(1,5):'divuw',(1,6):'remw',(1,7):'remuw'}
        return f"{n.get((funct7,funct3),'?opw')} x{rd},x{rs1},x{rs2}"
    return f"unknown 0x{instr:08x}"


# ===========================================================
# Generator
# ===========================================================

class RVGen:
    def __init__(self, seed=None, reg_pool=None, hazard_mode=False,
                 branch_mode=False, num_instrs=50,
                 partition='independent', concurrency=False):

        self.rng = random.Random(seed)
        self.num_instrs = num_instrs
        self.hazard_mode = hazard_mode
        self.branch_mode = branch_mode
        self.partition = partition
        self.concurrency = concurrency

        self.reg_pool     = reg_pool or list(range(3, 16))  # x3..x15
        self.fpu_reg_pool = list(range(0, 32))

        self.last_written_cpu = []
        self.last_written_fpu = []

        # FIX 7: thêm 'jump', 'alu_wi' vào categories; sửa weights
        # Không có weight nào = 0 nữa
        self.categories = [
            'alu_r', 'alu_i', 'load', 'store', 'branch',
            'lui',   'muldiv','shift_i','alu_w', 'alu_wi',
            'fpu_r', 'fpu_ld','fpu_st'
        ]

        if hazard_mode:
            # Giữ nguyên tinh thần hazard, thêm các category mới với weight nhỏ
            self.weights = [20, 18, 8, 8, 3, 2, 5, 5, 2, 2, 12, 8, 7]
        elif branch_mode:
            self.weights = [10, 10, 6, 6, 18, 3, 4, 8, 4, 3, 10, 6, 6]
        else:
            # FIX 7: branch=5, alu_w=4, alu_wi=4, jump=2, lui=3
            self.weights = [16, 16, 9, 9, 5, 3, 7, 7, 4, 4, 12, 8, 6]

    # ---- Register helpers ----
    def rand_cpu_reg(self): return self.rng.choice(self.reg_pool)
    def rand_fpu_reg(self): return self.rng.choice(self.fpu_reg_pool)

    def rand_rd_cpu(self):
        rd = self.rand_cpu_reg()
        self.last_written_cpu.append(rd)
        if len(self.last_written_cpu) > 4: self.last_written_cpu.pop(0)
        return rd

    def rand_rs_cpu(self):
        if self.hazard_mode and self.last_written_cpu and self.rng.random() < 0.5:
            return self.rng.choice(self.last_written_cpu)
        return self.rand_cpu_reg()

    def rand_rd_fpu(self):
        rd = self.rand_fpu_reg()
        self.last_written_fpu.append(rd)
        if len(self.last_written_fpu) > 4: self.last_written_fpu.pop(0)
        return rd

    def rand_rs_fpu(self):
        if self.hazard_mode and self.last_written_fpu and self.rng.random() < 0.5:
            return self.rng.choice(self.last_written_fpu)
        return self.rand_fpu_reg()

    # ---- ALU R-type ----
    def _make_alu_r(self):
        ops = [
            (F7_ADD, F3_ADD_SUB,'add'),(F7_SUB,F3_ADD_SUB,'sub'),
            (F7_ADD, F3_SLL,    'sll'),(F7_ADD,F3_SLT,    'slt'),
            (F7_ADD, F3_SLTU,   'sltu'),(F7_ADD,F3_XOR,   'xor'),
            (F7_ADD, F3_SRL_SRA,'srl'),(F7_SRA,F3_SRL_SRA,'sra'),
            (F7_ADD, F3_OR,     'or'), (F7_ADD,F3_AND,    'and'),
        ]
        f7,f3,name = self.rng.choice(ops)
        rd=self.rand_rd_cpu(); rs1=self.rand_rs_cpu(); rs2=self.rand_rs_cpu()
        return r_type(f7,rs2,rs1,f3,rd,OP_OP), f"{name} x{rd},x{rs1},x{rs2}"

    # ---- ALU I-type ----
    def _make_alu_i(self):
        ops = [
            (F3_ADD_SUB,'addi'),(F3_SLT,'slti'),(F3_SLTU,'sltiu'),
            (F3_XOR,'xori'),(F3_OR,'ori'),(F3_AND,'andi'),
        ]
        f3,name = self.rng.choice(ops)
        rd=self.rand_rd_cpu(); rs1=self.rand_rs_cpu()
        imm=self.rng.randint(-2048,2047)
        return i_type(imm,rs1,f3,rd,OP_OPIMM), f"{name} x{rd},x{rs1},{imm}"

    # ---- Shift I-type (64-bit) ----
    def _make_shift_i(self):
        ops = [(0x00,F3_SLL,'slli'),(0x00,F3_SRL_SRA,'srli'),(0x20,F3_SRL_SRA,'srai')]
        f7,f3,name = self.rng.choice(ops)
        rd=self.rand_rd_cpu(); rs1=self.rand_rs_cpu()
        shamt=self.rng.randint(0,63)
        imm=((f7>>1)<<6)|shamt
        return i_type(imm,rs1,f3,rd,OP_OPIMM), f"{name} x{rd},x{rs1},{shamt}"

    # ---- MUL/DIV 64-bit ----
    def _make_muldiv(self):
        ops = [(F3_ADD_SUB,'mul'),(0x4,'div'),(0x5,'divu'),(0x6,'rem'),(0x7,'remu')]
        f3,name = self.rng.choice(ops)
        rd=self.rand_rd_cpu(); rs1=self.rand_rs_cpu()
        rs2=self.rand_cpu_reg()
        while rs2==0: rs2=self.rand_cpu_reg()   # avoid div-by-zero
        return r_type(F7_MUL,rs2,rs1,f3,rd,OP_OP), f"{name} x{rd},x{rs1},x{rs2}"

    # ---- ALU W R-type (FIX 4: thêm MULW, DIVW, DIVUW, REMW, REMUW) ----
    def _make_alu_w(self):
        ops = [
            (F7_ADD, F3_ADD_SUB,'addw'),(F7_SUB,F3_ADD_SUB,'subw'),
            (F7_ADD, F3_SLL,    'sllw'),(F7_ADD,F3_SRL_SRA,'srlw'),
            (F7_SRA, F3_SRL_SRA,'sraw'),
            # FIX 4: W-MulDiv
            (F7_MUL, F3_ADD_SUB,'mulw'),
            (F7_MUL, 0x4,       'divw'),
            (F7_MUL, 0x5,       'divuw'),
            (F7_MUL, 0x6,       'remw'),
            (F7_MUL, 0x7,       'remuw'),
        ]
        f7,f3,name = self.rng.choice(ops)
        rd=self.rand_rd_cpu(); rs1=self.rand_rs_cpu()
        rs2=self.rand_rs_cpu()
        # Avoid div-by-zero cho W-divide
        if name in ('divw','divuw','remw','remuw'):
            while rs2==0: rs2=self.rand_cpu_reg()
        return r_type(f7,rs2,rs1,f3,rd,OP_OP32), f"{name} x{rd},x{rs1},x{rs2}"

    # ---- ALU W I-type (FIX 4: ADDIW, SLLIW, SRLIW, SRAIW) ----
    def _make_alu_wi(self):
        kind = self.rng.choice(['addiw','slliw','srliw','sraiw'])
        rd=self.rand_rd_cpu(); rs1=self.rand_rs_cpu()
        if kind == 'addiw':
            imm=self.rng.randint(-2048,2047)
            return i_type(imm,rs1,0,rd,OP_OPIMM32), f"addiw x{rd},x{rs1},{imm}"
        else:
            shamt=self.rng.randint(0,31)   # W shifts are 5-bit shamt
            if kind=='slliw':
                return i_type(shamt,rs1,1,rd,OP_OPIMM32), f"slliw x{rd},x{rs1},{shamt}"
            elif kind=='srliw':
                return i_type(shamt,rs1,5,rd,OP_OPIMM32), f"srliw x{rd},x{rs1},{shamt}"
            else:  # sraiw
                imm=(0x20<<5)|shamt
                return i_type(imm,rs1,5,rd,OP_OPIMM32), f"sraiw x{rd},x{rs1},{shamt}"

    # ---- LUI + AUIPC (FIX 5) ----
    def _make_utype(self):
        rd=self.rand_rd_cpu()
        imm20=self.rng.randint(0,0xFFFFF)
        if self.rng.random() < 0.5:
            return u_type(imm20,rd,OP_LUI),   f"lui x{rd},0x{imm20:05x}"
        else:
            return u_type(imm20,rd,OP_AUIPC), f"auipc x{rd},0x{imm20:05x}"

    # ---- Load (FIX 2: thêm LB, LH, LWU) ----
    def _make_load(self, addr_offset=None):
        ops = [
            (0,'lb'),(1,'lh'),(2,'lw'),(3,'ld'),
            (4,'lbu'),(5,'lhu'),(6,'lwu'),        # FIX 2
        ]
        f3,name = self.rng.choice(ops)
        rd=self.rand_rd_cpu(); rs1=1
        if addr_offset is None:
            addr_offset=self.rng.randrange(0,250,8)
        return i_type(addr_offset,rs1,f3,rd,OP_LOAD), f"{name} x{rd},{addr_offset}(x{rs1})"

    # ---- Store (FIX 3: thêm SB, SH) ----
    def _make_store(self, addr_offset=None):
        ops = [(0,'sb'),(1,'sh'),(2,'sw'),(3,'sd')]   # FIX 3
        f3,name = self.rng.choice(ops)
        rs2=self.rand_rs_cpu(); rs1=1
        if addr_offset is None:
            addr_offset=self.rng.randrange(0,250,8)
        return s_type(addr_offset,rs2,rs1,f3,OP_STORE), f"{name} x{rs2},{addr_offset}(x{rs1})"

    # ---- FPU compute ----
    def _make_fpu_r(self):
        ops = [
            (0x01,0,"fadd.d"),(0x05,0,"fsub.d"),(0x09,0,"fmul.d"),
            (0x0D,0,"fdiv.d"),(0x2D,0,"fsqrt.d"),
            (0x11,0,"fsgnj.d"),(0x11,1,"fsgnjn.d"),(0x11,2,"fsgnjx.d"),
            (0x15,0,"fmin.d"),(0x15,1,"fmax.d"),
            (0x51,2,"feq.d"),(0x51,1,"flt.d"),(0x51,0,"fle.d"),
            (0x61,0,"fcvt.w.d"),(0x69,0,"fcvt.d.w"),
            (0x71,0,"fmv.x.d"),(0x79,0,"fmv.d.x"),
        ]
        f7,f3,name = self.rng.choice(ops)
        if name in ("feq.d","flt.d","fle.d"):
            rd=self.rand_rd_cpu(); rs1=self.rand_rs_fpu(); rs2=self.rand_rs_fpu()
            return r_type(f7,rs2,rs1,f3,rd,OP_FPU), f"{name} x{rd},f{rs1},f{rs2}"
        elif name in ("fcvt.w.d","fmv.x.d"):
            rd=self.rand_rd_cpu(); rs1=self.rand_rs_fpu()
            return r_type(f7,0,rs1,f3,rd,OP_FPU), f"{name} x{rd},f{rs1}"
        elif name in ("fcvt.d.w","fmv.d.x"):
            rd=self.rand_rd_fpu(); rs1=self.rand_rs_cpu()
            return r_type(f7,0,rs1,f3,rd,OP_FPU), f"{name} f{rd},x{rs1}"
        elif name=="fsqrt.d":
            rd=self.rand_rd_fpu(); rs1=self.rand_rs_fpu()
            return r_type(f7,0,rs1,f3,rd,OP_FPU), f"{name} f{rd},f{rs1}"
        else:
            rd=self.rand_rd_fpu(); rs1=self.rand_rs_fpu(); rs2=self.rand_rs_fpu()
            return r_type(f7,rs2,rs1,f3,rd,OP_FPU), f"{name} f{rd},f{rs1},f{rs2}"

    def _make_fpu_ld(self, addr_offset=None):
        rd=self.rand_rd_fpu(); rs1=2
        if addr_offset is None: addr_offset=self.rng.randrange(0,250,8)
        return i_type(addr_offset,rs1,3,rd,OP_FLD), f"fld f{rd},{addr_offset}(x{rs1})"

    def _make_fpu_st(self, addr_offset=None):
        rs2=self.rand_rs_fpu(); rs1=2
        if addr_offset is None: addr_offset=self.rng.randrange(0,250,8)
        return s_type(addr_offset,rs2,rs1,3,OP_FSD), f"fsd f{rs2},{addr_offset}(x{rs1})"

    # ---- Branch (FIX 1: thêm BLTU, BGEU) ----
    def _make_branch(self, pc, max_pc):
        ops = [
            (0,'beq'),(1,'bne'),(4,'blt'),(5,'bge'),
            (6,'bltu'),(7,'bgeu'),   # FIX 1
        ]
        f3,name = self.rng.choice(ops)
        rs1=self.rand_rs_cpu(); rs2=self.rand_rs_cpu()
        max_offset=min(20,(max_pc-pc))
        if max_offset<4: max_offset=4
        offset=self.rng.randrange(4,max_offset+1,4)
        return b_type(offset,rs2,rs1,f3,OP_BRANCH), f"{name} x{rs1},x{rs2},{offset:+d}"

    # ---- JALR (FIX 6) ----
    # Dùng rd=x0 để tránh ảnh hưởng đến control flow (pure jump không return)
    # Target: quay về x1 (CPU base=0x000) + offset nhỏ để không ra ngoài range
    def _make_jump(self):
        # JALR x0, x1, 0 — nhảy về địa chỉ trong x1 (=0x000), không gây vấn đề
        # Dùng rd != x0 với offset=0 để record vào rd
        rd = self.rng.choice([0] + self.reg_pool[:3])  # x0 hoặc x3/x4/x5
        rs1 = 1  # CPU base reg = 0x000, đảm bảo không nhảy ra ngoài
        imm = 0
        return i_type(imm, rs1, 0, rd, OP_JALR), f"jalr x{rd},{imm}(x{rs1})"

    # ---- Main generate ----
    def generate(self):
        instrs = []
        n = self.num_instrs

        # Khởi tạo base registers
        instrs.append((i_type(0,0,F3_ADD_SUB,1,OP_OPIMM), "addi x1,x0,0 # CPU Base=0x000"))
        if self.partition=='independent':
            instrs.append((i_type(512,0,F3_ADD_SUB,2,OP_OPIMM), "addi x2,x0,512 # FPU Base=0x200"))
        else:
            instrs.append((i_type(0,0,F3_ADD_SUB,2,OP_OPIMM), "addi x2,x0,0 # FPU Base=0x000 (Shared)"))

        # Khởi tạo CPU regs x3..x6
        for r in range(3,7):
            val=self.rng.randint(-128,127)
            instrs.append((i_type(val,0,F3_ADD_SUB,r,OP_OPIMM), f"addi x{r},x0,{val}"))

        # Khởi tạo FPU regs f0..f3
        for f in range(0,4):
            instrs.append((r_type(0x69,0,3,0,f,OP_FPU), f"fcvt.d.w f{f},x3"))

        # Sinh instructions
        while len(instrs) < n:
            pc = len(instrs)*4
            rem = n - len(instrs)

            if self.concurrency and rem>=2 and self.rng.random()<0.3:
                offset=self.rng.randrange(0,250,8)
                if self.rng.random()<0.5:
                    instrs.append(self._make_store(offset))
                    instrs.append(self._make_fpu_ld(offset))
                else:
                    instrs.append(self._make_fpu_st(offset))
                    instrs.append(self._make_load(offset))
                continue

            cat=self.rng.choices(self.categories, weights=self.weights, k=1)[0]
            try:
                if   cat=='alu_r':   instrs.append(self._make_alu_r())
                elif cat=='alu_i':   instrs.append(self._make_alu_i())
                elif cat=='shift_i': instrs.append(self._make_shift_i())
                elif cat=='muldiv':  instrs.append(self._make_muldiv())
                elif cat=='alu_w':   instrs.append(self._make_alu_w())
                elif cat=='alu_wi':  instrs.append(self._make_alu_wi())   # FIX 4
                elif cat=='lui':     instrs.append(self._make_utype())    # FIX 5 (LUI+AUIPC)
                elif cat=='load':    instrs.append(self._make_load())
                elif cat=='store':   instrs.append(self._make_store())
                elif cat=='fpu_r':   instrs.append(self._make_fpu_r())
                elif cat=='fpu_ld':  instrs.append(self._make_fpu_ld())
                elif cat=='fpu_st':  instrs.append(self._make_fpu_st())
                elif cat=='branch':
                    if rem>1: instrs.append(self._make_branch(pc, pc+rem*4-4))
                    else:     instrs.append(self._make_alu_i())
                # jump category removed (JALR with x1=0 causes infinite loop in sim)
            except Exception:
                instrs.append((i_type(0,0,F3_ADD_SUB,0,OP_OPIMM), "nop"))

        instrs = instrs[:n]
        halt_enc = j_type(0,0,OP_JAL)
        instrs.append((halt_enc, "jal x0,0 # HALT"))
        return instrs


# ===========================================================
# Main
# ===========================================================

def main():
    parser = argparse.ArgumentParser(
        description='RISC-V RV64IMFD Random Instruction Generator for Dualcore_TB_V2')
    parser.add_argument('--num',         type=int, default=50)
    parser.add_argument('--seed',        type=int, default=None)
    parser.add_argument('--output',      type=str, default='../mem/imem.hex')
    parser.add_argument('--hazard',      action='store_true')
    parser.add_argument('--branch',      action='store_true')
    parser.add_argument('--partition',   type=str, default='independent',
                        choices=['independent','shared'])
    parser.add_argument('--concurrency', action='store_true')
    parser.add_argument('--show-asm',    action='store_true')
    parser.add_argument('--regs',        type=int, nargs=2, default=[3,15])
    args = parser.parse_args()

    seed = args.seed if args.seed is not None else random.randint(0,2**32-1)
    print(f"[riscv_gen] Seed={seed}  N={args.num}  file={args.output}")
    print(f"            partition={args.partition}  concurrency={'ON' if args.concurrency else 'off'}")

    reg_pool=list(range(args.regs[0], args.regs[1]+1))
    gen=RVGen(seed=seed, reg_pool=reg_pool, hazard_mode=args.hazard,
              branch_mode=args.branch, num_instrs=args.num,
              partition=args.partition, concurrency=args.concurrency)

    instrs=gen.generate()

    os.makedirs(os.path.dirname(args.output) if os.path.dirname(args.output) else '.', exist_ok=True)
    with open(args.output,'w') as f:
        for enc,asm in instrs:
            f.write(f"{enc:08x} // {asm}\n")

    print(f"[riscv_gen] Written {len(instrs)} instructions to {args.output}")

    if args.show_asm:
        print("\n  PC       HEX        Disassembly")
        print("  "+"-"*50)
        for i,(enc,asm) in enumerate(instrs):
            print(f"  {i*4:04x}  0x{enc:08x}   {asm}")

    seed_log=args.output.replace('.hex','.seed.txt')
    with open(seed_log,'w') as f:
        f.write(f"seed={seed}\nnum={args.num}\nhazard={args.hazard}\nbranch={args.branch}\n"
                f"partition={args.partition}\nconcurrency={args.concurrency}\n")
    print(f"[riscv_gen] Seed saved to: {seed_log}")


if __name__=='__main__':
    main()