#!/usr/bin/env python3
"""
regressive_bisect.py — Regressive Instruction Bisect for Dualcore_TB_V2
=========================================================================
Chạy bisect toàn bộ (không stop-on-fail) qua nhiều seed ngẫu nhiên.
Mục đích: thu thập TẤT CẢ instruction type gây lỗi, phân loại theo
opcode/funct3/funct7 để xác định root cause.

Usage:
    cd TB/sim
    py ../gen/regressive_bisect.py --runs 5 --num 50
    py ../gen/regressive_bisect.py --runs 10 --num 30 --seeds 42,1337,9999
    py ../gen/regressive_bisect.py --runs 3  --num 20 --full  # full bisect mỗi run
"""

import subprocess
import sys
import os
import re
import random
import argparse
import shutil
from datetime import datetime
from collections import defaultdict

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
TB_DIR     = os.path.dirname(SCRIPT_DIR)
SIM_DIR    = os.path.join(TB_DIR, 'sim')
IMEM_HEX   = os.path.join(TB_DIR, 'mem', 'imem.hex')
IMEM_BAK   = os.path.join(TB_DIR, 'mem', 'imem_regbisect.bak')
GEN_SCRIPT = os.path.join(SCRIPT_DIR, 'riscv_gen.py')
HALT_INSTR = "0000006f // jal x0, 0 # HALT"

# ===================================================================
# Instruction Decoder
# ===================================================================

OPCODES = {
    0x37: 'LUI',
    0x17: 'AUIPC',
    0x6F: 'JAL',
    0x67: 'JALR',
    0x63: 'BRANCH',
    0x03: 'LOAD',
    0x23: 'STORE',
    0x13: 'OP-IMM',
    0x33: 'OP',
    0x1B: 'OP-IMM-W',
    0x3B: 'OP-W',
    0x43: 'FMADD',
    0x47: 'FMSUB',
    0x4B: 'FNMSUB',
    0x4F: 'FNMADD',
    0x53: 'OP-FP',
    0x07: 'LOAD-FP',
    0x27: 'STORE-FP',
}

F3_NAMES_BRANCH = {0:'BEQ', 1:'BNE', 4:'BLT', 5:'BGE', 6:'BLTU', 7:'BGEU'}
F3_NAMES_LOAD   = {0:'LB', 1:'LH', 2:'LW', 3:'LD', 4:'LBU', 5:'LHU', 6:'LWU'}
F3_NAMES_STORE  = {0:'SB', 1:'SH', 2:'SW', 3:'SD'}
F3_NAMES_OPIMM  = {0:'ADDI', 2:'SLTI', 3:'SLTIU', 4:'XORI', 6:'ORI', 7:'ANDI', 1:'SLLI', 5:'SRLI/SRAI'}
F3_NAMES_OP     = {
    (0x00,0):'ADD',   (0x20,0):'SUB',  (0x00,1):'SLL',   (0x00,2):'SLT',
    (0x00,3):'SLTU',  (0x00,4):'XOR',  (0x00,5):'SRL',   (0x20,5):'SRA',
    (0x00,6):'OR',    (0x00,7):'AND',
    (0x01,0):'MUL',   (0x01,1):'MULH', (0x01,2):'MULHSU',(0x01,3):'MULHU',
    (0x01,4):'DIV',   (0x01,5):'DIVU', (0x01,6):'REM',   (0x01,7):'REMU',
}
F3_NAMES_OPW    = {
    (0x00,0):'ADDW',  (0x20,0):'SUBW', (0x00,1):'SLLW',
    (0x00,5):'SRLW',  (0x20,5):'SRAW',
    (0x01,0):'MULW',  (0x01,4):'DIVW', (0x01,5):'DIVUW',
    (0x01,6):'REMW',  (0x01,7):'REMUW',
}


def decode_instr(enc: int) -> str:
    """Decode instruction encoding vào human-readable string."""
    opcode = enc & 0x7F
    funct3 = (enc >> 12) & 0x7
    funct7 = (enc >> 25) & 0x7F
    rd  = (enc >> 7)  & 0x1F
    rs1 = (enc >> 15) & 0x1F
    rs2 = (enc >> 20) & 0x1F

    op_name = OPCODES.get(opcode, f'UNK({opcode:#04x})')

    if opcode == 0x33:  # OP
        name = F3_NAMES_OP.get((funct7, funct3), f'OP_f3={funct3}_f7={funct7:#04x}')
        return f'{name} x{rd}, x{rs1}, x{rs2}'
    elif opcode == 0x3B:  # OP-W
        name = F3_NAMES_OPW.get((funct7, funct3), f'OPW_f3={funct3}_f7={funct7:#04x}')
        return f'{name} x{rd}, x{rs1}, x{rs2}'
    elif opcode == 0x13:  # OP-IMM
        imm = (enc >> 20) & 0xFFF
        if imm >= 0x800: imm -= 0x1000
        name = F3_NAMES_OPIMM.get(funct3, f'OPIMM_f3={funct3}')
        if funct3 == 5:
            name = 'SRAI' if funct7 == 0x20 else 'SRLI'
            shamt = (enc >> 20) & 0x3F
            return f'{name} x{rd}, x{rs1}, {shamt}'
        elif funct3 == 1:
            shamt = (enc >> 20) & 0x3F
            return f'SLLI x{rd}, x{rs1}, {shamt}'
        return f'{name} x{rd}, x{rs1}, {imm}'
    elif opcode == 0x1B:  # OP-IMM-W
        imm = (enc >> 20) & 0xFFF
        if imm >= 0x800: imm -= 0x1000
        return f'OPIMMW_f3={funct3} x{rd}, x{rs1}, {imm}'
    elif opcode == 0x03:  # LOAD
        imm = (enc >> 20) & 0xFFF
        if imm >= 0x800: imm -= 0x1000
        name = F3_NAMES_LOAD.get(funct3, f'LOAD_f3={funct3}')
        return f'{name} x{rd}, {imm}(x{rs1})'
    elif opcode == 0x23:  # STORE
        imm = ((enc >> 25) << 5) | ((enc >> 7) & 0x1F)
        if imm >= 0x800: imm -= 0x1000
        name = F3_NAMES_STORE.get(funct3, f'STORE_f3={funct3}')
        return f'{name} x{rs2}, {imm}(x{rs1})'
    elif opcode == 0x63:  # BRANCH
        b12 = (enc >> 31) & 1
        b11 = (enc >> 7)  & 1
        b10_5 = (enc >> 25) & 0x3F
        b4_1  = (enc >> 8)  & 0xF
        imm = (b12<<12)|(b11<<11)|(b10_5<<5)|(b4_1<<1)
        if imm >= 0x1000: imm -= 0x2000
        name = F3_NAMES_BRANCH.get(funct3, f'BR_f3={funct3}')
        return f'{name} x{rs1}, x{rs2}, {imm:+d}'
    elif opcode == 0x37:  # LUI
        imm20 = (enc >> 12) & 0xFFFFF
        return f'LUI x{rd}, 0x{imm20:05x}'
    elif opcode == 0x17:  # AUIPC
        imm20 = (enc >> 12) & 0xFFFFF
        return f'AUIPC x{rd}, 0x{imm20:05x}'
    elif opcode == 0x6F:  # JAL
        b20   = (enc >> 31) & 1
        b10_1 = (enc >> 21) & 0x3FF
        b11   = (enc >> 20) & 1
        b19_12= (enc >> 12) & 0xFF
        imm = (b20<<20)|(b19_12<<12)|(b11<<11)|(b10_1<<1)
        if imm >= 0x100000: imm -= 0x200000
        return f'JAL x{rd}, {imm:+d}'
    elif opcode == 0x67:  # JALR
        imm = (enc >> 20) & 0xFFF
        if imm >= 0x800: imm -= 0x1000
        return f'JALR x{rd}, {imm}(x{rs1})'
    elif opcode == 0x07:  # LOAD-FP (fld)
        imm = (enc >> 20) & 0xFFF
        if imm >= 0x800: imm -= 0x1000
        return f"fld f{rd}, {imm}(x{rs1})"
    elif opcode == 0x27:  # STORE-FP (fsd)
        imm = ((enc >> 25) << 5) | ((enc >> 7) & 0x1F)
        if imm >= 0x800: imm -= 0x1000
        return f"fsd f{rs2}, {imm}(x{rs1})"
    elif opcode == 0x53:  # OP-FP
        if funct7 == 0x01: return f"fadd.d f{rd}, f{rs1}, f{rs2}"
        if funct7 == 0x05: return f"fsub.d f{rd}, f{rs1}, f{rs2}"
        if funct7 == 0x09: return f"fmul.d f{rd}, f{rs1}, f{rs2}"
        if funct7 == 0x0D: return f"fdiv.d f{rd}, f{rs1}, f{rs2}"
        if funct7 == 0x2D: return f"fsqrt.d f{rd}, f{rs1}"
        if funct7 == 0x11:
            names = {0:"fsgnj.d", 1:"fsgnjn.d", 2:"fsgnjx.d"}
            return f"{names.get(funct3, 'fsgnj.d')} f{rd}, f{rs1}, f{rs2}"
        if funct7 == 0x15:
            names = {0:"fmin.d", 1:"fmax.d"}
            return f"{names.get(funct3, 'fmin.d')} f{rd}, f{rs1}, f{rs2}"
        if funct7 == 0x51:
            names = {0:"fle.d", 1:"flt.d", 2:"feq.d"}
            return f"{names.get(funct3, 'fle.d')} x{rd}, f{rs1}, f{rs2}"
        if funct7 == 0x61:
            return f"fcvt.w.d x{rd}, f{rs1}"
        if funct7 == 0x69:
            return f"fcvt.d.w f{rd}, x{rs1}"
        if funct7 == 0x71:
            return f"fmv.x.d x{rd}, f{rs1}"
        if funct7 == 0x79:
            return f"fmv.d.x f{rd}, x{rs1}"
        return f"fpu_op f{rd}, f{rs1}, f{rs2} (f7=0x{funct7:02x})"
    elif opcode in (0x43, 0x47, 0x4B, 0x4F):  # FMADD/FMSUB/FNMSUB/FNMADD
        rs3 = (enc >> 27) & 0x1F
        name = OPCODES.get(opcode, 'FMADD').lower()
        return f"{name}.d f{rd}, f{rs1}, f{rs2}, f{rs3}"
    else:
        return f'{op_name} (raw={enc:#010x})'


def instr_category(enc: int) -> str:
    """Phân loại instruction thành category ngắn gọn."""
    opcode = enc & 0x7F
    funct3 = (enc >> 12) & 0x7
    funct7 = (enc >> 25) & 0x7F
    if opcode == 0x33:
        if funct7 == 0x01:
            return f'MUL/DIV_f3={funct3}'
        return f'OP_R_f7={funct7:#04x}_f3={funct3}'
    elif opcode == 0x3B:
        return f'OP_W_f7={funct7:#04x}_f3={funct3}'
    elif opcode == 0x13:
        if funct3 == 5:
            return 'SRAI' if (funct7 == 0x20) else 'SRLI'
        if funct3 == 1:
            return 'SLLI'
        return f'OP_IMM_f3={funct3}'
    elif opcode == 0x03:
        return f'LOAD_f3={funct3}'
    elif opcode == 0x23:
        return f'STORE_f3={funct3}'
    elif opcode == 0x63:
        return f'BRANCH_f3={funct3}'
    elif opcode == 0x37:
        return 'LUI'
    elif opcode == 0x17:
        return 'AUIPC'
    elif opcode == 0x6F:
        return 'JAL'
    elif opcode == 0x67:
        return 'JALR'
    elif opcode == 0x07:
        return 'LOAD-FP'
    elif opcode == 0x27:
        return 'STORE-FP'
    elif opcode == 0x53:
        names = {
            0x01: 'FADD.D', 0x05: 'FSUB.D', 0x09: 'FMUL.D', 0x0D: 'FDIV.D',
            0x2D: 'FSQRT.D', 0x11: 'FSGNJ.D', 0x15: 'FMIN/MAX.D', 0x51: 'FCMP.D',
            0x61: 'FCVT.W.D', 0x69: 'FCVT.D.W', 0x71: 'FMV.X.D', 0x79: 'FMV.D.X'
        }
        return names.get(funct7, f'OP-FP_f7={funct7:#02x}')
    elif opcode in (0x43, 0x47, 0x4B, 0x4F):
        names = {0x43: 'FMADD.D', 0x47: 'FMSUB.D', 0x4B: 'FNMSUB.D', 0x4F: 'FNMADD.D'}
        return names.get(opcode, 'FMADD-family')
    else:
        return f'UNK_{opcode:#04x}'


# ===================================================================
# File utilities
# ===================================================================

def read_instructions(hex_file):
    instrs = []
    with open(hex_file, 'r') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            hex_part = line.split('//')[0].strip().lower()
            if hex_part == '0000006f' or hex_part == '00000013':
                continue
            instrs.append(line)
    return instrs


def write_subset_hex(instrs, n, out_path):
    with open(out_path, 'w') as f:
        for i in range(n):
            f.write(instrs[i] + '\n')
        f.write(HALT_INSTR + '\n')


# ===================================================================
# Simulation runner
# ===================================================================

def run_simulation(test_name, uvm_tb_dir):
    env = os.environ.copy()
    env['UVM_TB_DIR'] = uvm_tb_dir
    cmd = ['make', 'run', f'test_name={test_name}']
    try:
        r = subprocess.run(cmd, cwd=SIM_DIR, capture_output=True, text=True,
                           env=env, timeout=120)
    except subprocess.TimeoutExpired:
        return None

    output = r.stdout + r.stderr
    cpu_pass_m = re.search(r'CPU RF\s*:\s*PASS=(\d+)\s*/\s*(\d+)\s*\|\s*FAIL=(\d+)', output)
    fpu_pass_m = re.search(r'FPU RF\s*:\s*PASS=(\d+)\s*/\s*(\d+)\s*\|\s*FAIL=(\d+)', output)
    dc_pass_m  = re.search(r'D-Cache\s*:\s*PASS=(\d+)\s*/\s*(\d+)\s*\|\s*FAIL=(\d+)', output)

    cpu_fail_details = re.findall(
        r'FAIL x(\d+)\s*\|\s*DUT=(0x[0-9a-fA-FxX]+)\s*\|\s*EXP=(0x[0-9a-fA-FxX]+)', output)
    dc_fail_details  = re.findall(
        r'FAIL mem\[(\d+)\]\s*\|\s*DUT=(0x[0-9a-fA-FxX]+)\s*\|\s*EXP=(0x[0-9a-fA-FxX]+)', output)

    return {
        'cpu_pass': int(cpu_pass_m.group(1)) if cpu_pass_m else -1,
        'cpu_fail': int(cpu_pass_m.group(3)) if cpu_pass_m else -1,
        'fpu_pass': int(fpu_pass_m.group(1)) if fpu_pass_m else -1,
        'fpu_fail': int(fpu_pass_m.group(3)) if fpu_pass_m else -1,
        'dc_pass':  int(dc_pass_m.group(1))  if dc_pass_m  else -1,
        'dc_fail':  int(dc_pass_m.group(3))  if dc_pass_m  else -1,
        'cpu_fail_details': cpu_fail_details,
        'dc_fail_details':  dc_fail_details,
    }


# ===================================================================
# Core bisect logic (one program)
# ===================================================================

def bisect_one_program(all_instrs, test_name, uvm_tb_dir, full=False):
    """
    Chạy bisect cho một chương trình.
    full=True: chạy tất cả N instruction, không stop.
    full=False: chỉ chạy đến instr đầu tiên fail thêm 5 instrs để confirm.
    Returns: list of fail_records [{n, enc, asm, category, cpu_fail_details, dc_fail_details}]
    """
    total = len(all_instrs)
    fail_records = []
    first_fail_at = None

    for n in range(1, total + 1):
        write_subset_hex(all_instrs, n, IMEM_HEX)
        sim = run_simulation(test_name, uvm_tb_dir)
        if sim is None:
            print(f'  [{n:3d}/{total}] TIMEOUT')
            continue

        cpu_ok = sim['cpu_fail'] == 0
        fpu_ok = sim['fpu_fail'] == 0
        dc_ok  = sim['dc_fail']  == 0
        all_ok = cpu_ok and fpu_ok and dc_ok

        instr_line = all_instrs[n - 1]
        hex_part   = instr_line.split('//')[0].strip()
        try:
            enc = int(hex_part, 16)
        except ValueError:
            enc = 0
        asm      = instr_line.split('//')[-1].strip() if '//' in instr_line else decode_instr(enc)
        category = instr_category(enc)

        status = 'PASS' if all_ok else 'FAIL'
        print(f'  [{n:3d}/{total}] {hex_part}  {asm:35s}  {status}  '
              f'CPU={sim["cpu_pass"]}/32  FPU={sim["fpu_pass"]}/32  DC={sim["dc_pass"]}/128')

        if not all_ok:
            fail_records.append({
                'n': n, 'enc': enc, 'asm': asm, 'category': category,
                'cpu_fail_details': sim['cpu_fail_details'],
                'dc_fail_details':  sim['dc_fail_details'],
                'cpu_fail': sim['cpu_fail'], 'fpu_fail': sim['fpu_fail'], 'dc_fail': sim['dc_fail'],
            })
            if first_fail_at is None:
                first_fail_at = n
                if not full:
                    # Chạy thêm 5 instructions để capture pattern thì dừng
                    end_at = min(total, n + 5)
                    if n >= end_at:
                        break

    return fail_records


# ===================================================================
# Generator
# ===================================================================

def generate_program(seed, num, hazard=False, branch=False):
    cmd = [sys.executable, GEN_SCRIPT,
           '--seed', str(seed), '--num', str(num),
           '--output', IMEM_HEX]
    if hazard: cmd.append('--hazard')
    if branch:  cmd.append('--branch')
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.returncode == 0


# ===================================================================
# Main
# ===================================================================

def main():
    parser = argparse.ArgumentParser(description='Regressive bisect debugger for Dualcore_TB_V2')
    parser.add_argument('--runs',    type=int,   default=5,   help='Number of regression runs')
    parser.add_argument('--num',     type=int,   default=50,  help='Instructions per program')
    parser.add_argument('--seeds',   type=str,   default='',  help='Comma-separated seeds (optional)')
    parser.add_argument('--hazard',  action='store_true',     help='Hazard-heavy mode')
    parser.add_argument('--branch',  action='store_true',     help='Branch-heavy mode')
    parser.add_argument('--full',    action='store_true',     help='Full bisect (no early stop)')
    parser.add_argument('--test',    type=str,   default='demo_test', help='UVM test name')
    parser.add_argument('--uvm-dir', type=str,   default=None)
    args = parser.parse_args()

    uvm_dir = args.uvm_dir or TB_DIR

    if args.seeds:
        seeds = [int(s.strip()) for s in args.seeds.split(',') if s.strip()]
    else:
        seeds = [random.randint(0, 2**31) for _ in range(args.runs)]

    timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
    log_file  = os.path.join(SIM_DIR, f'regressive_{timestamp}.log')

    print(f"\n{'='*72}")
    print(f"  REGRESSIVE BISECT DEBUGGER")
    print(f"  Runs={len(seeds)}  InstrPerRun={args.num}  Full={args.full}")
    print(f"  Log: {log_file}")
    print(f"{'='*72}\n")

    # Aggregate data across all runs
    fail_by_category   = defaultdict(list)   # category -> [fail_records]
    fail_by_opcode     = defaultdict(int)    # opcode_name -> count
    context_before_fail= defaultdict(list)   # category -> [prev_instr_category]
    all_fail_records   = []

    # Backup existing imem.hex
    if os.path.exists(IMEM_HEX):
        shutil.copy2(IMEM_HEX, IMEM_BAK)

    try:
        with open(log_file, 'w', encoding='utf-8') as lf:
            lf.write(f"Regressive bisect started: {timestamp}\n")
            lf.write(f"Runs={len(seeds)}  Num={args.num}  Full={args.full}\n\n")

            for run_i, seed in enumerate(seeds):
                print(f"\n--- RUN {run_i+1}/{len(seeds)}  seed={seed} ---")
                lf.write(f"\n=== RUN {run_i+1} seed={seed} ===\n")

                # Generate program
                ok = generate_program(seed, args.num, args.hazard, args.branch)
                if not ok:
                    print(f"  [!] Generator failed for seed={seed}")
                    lf.write("  GENERATOR FAILED\n")
                    continue

                # Read instructions from generated file
                all_instrs = read_instructions(IMEM_HEX)
                if not all_instrs:
                    print("  [!] No instructions generated")
                    continue

                print(f"  Generated {len(all_instrs)} instructions")
                lf.write(f"  Generated {len(all_instrs)} instructions\n")

                # Run bisect
                fail_records = bisect_one_program(all_instrs, args.test, uvm_dir, full=args.full)

                # Aggregate results (Only the FIRST failure of a run is the root cause)
                if fail_records:
                    rec = fail_records[0]
                    cat = rec['category']
                    fail_by_category[cat].append(rec)
                    fail_by_opcode[cat] += 1
                    all_fail_records.append({'seed': seed, **rec})

                    # Record context: what instruction BEFORE the fail
                    if rec['n'] > 1:
                        prev_line = all_instrs[rec['n'] - 2]
                        prev_hex  = prev_line.split('//')[0].strip()
                        try:
                            prev_enc = int(prev_hex, 16)
                            context_before_fail[cat].append(instr_category(prev_enc))
                        except ValueError:
                            pass

                lf.write(f"  Fail count this run: {len(fail_records)}\n")
                for rec in fail_records:
                    lf.write(f"  [{rec['n']:3d}] {rec['category']:30s}  {rec['asm']}\n")
                    for reg, dut, exp in rec['cpu_fail_details']:
                        lf.write(f"      CPU FAIL x{reg}: DUT={dut} EXP={exp}\n")
                    for idx, dut, exp in rec['dc_fail_details']:
                        lf.write(f"      DC  FAIL mem[{idx}]: DUT={dut} EXP={exp}\n")

    finally:
        # Always restore
        if os.path.exists(IMEM_BAK):
            shutil.copy2(IMEM_BAK, IMEM_HEX)
            os.remove(IMEM_BAK)

    # ---- Print Summary ----
    print(f"\n{'='*72}")
    print(f"  REGRESSIVE BISECT SUMMARY")
    print(f"{'='*72}")
    print(f"  Total runs:   {len(seeds)}")
    print(f"  Total FAILs:  {len(all_fail_records)}")

    if fail_by_opcode:
        print(f"\n  Failure count by instruction category:")
        print(f"  {'Category':<35}  {'Count':>5}  Pct")
        print(f"  {'-'*55}")
        total_fails = len(all_fail_records)
        for cat, cnt in sorted(fail_by_opcode.items(), key=lambda x: -x[1]):
            pct = 100 * cnt / total_fails if total_fails else 0
            print(f"  {cat:<35}  {cnt:>5}  {pct:.0f}%")

        print(f"\n  Common instruction-before-fail patterns:")
        for cat, prevs in sorted(context_before_fail.items(), key=lambda x: -len(x[1])):
            prev_counts = defaultdict(int)
            for p in prevs:
                prev_counts[p] += 1
            top = sorted(prev_counts.items(), key=lambda x: -x[1])[:3]
            top_str = ', '.join(f"{p}({c})" for p, c in top)
            print(f"  {cat:<35} <- prev: {top_str}")
    else:
        print(f"\n  All {len(seeds)} runs PASSED!")

    print(f"\n  Log saved to: {log_file}")
    print(f"  Original imem.hex restored.")
    print(f"{'='*72}")


if __name__ == '__main__':
    main()
