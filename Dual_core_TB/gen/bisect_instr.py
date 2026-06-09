#!/usr/bin/env python3
"""
bisect_instr.py -- Incremental instruction debugging for Dualcore_TB_V2
=======================================================================
Takes the current imem.hex and runs the testbench incrementally:
  Run 1: instruction 1 + HALT
  Run 2: instructions 1-2 + HALT
  Run 3: instructions 1-3 + HALT
  ...
  Run N: instructions 1-N + HALT

At each step, checks CPU_RF, FPU_RF, and D-Cache.
Produces a summary table showing exactly which instruction introduces failures.

Usage:
    cd TB/sim
    py ../gen/bisect_instr.py
    py ../gen/bisect_instr.py --hex ../mem/imem.hex --start 1 --end 51
    py ../gen/bisect_instr.py --stop-on-fail
"""

import subprocess
import sys
import os
import re
import argparse
import shutil
from datetime import datetime

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
TB_DIR     = os.path.dirname(SCRIPT_DIR)
SIM_DIR    = os.path.join(TB_DIR, 'sim')
IMEM_HEX   = os.path.join(TB_DIR, 'mem', 'imem.hex')
IMEM_BAK   = os.path.join(TB_DIR, 'mem', 'imem.hex.bak')

HALT_INSTR = "0000006f // jal x0, 0 # HALT"


def read_instructions(hex_file):
    """Read all non-empty, non-HALT instruction lines from the hex file."""
    instrs = []
    with open(hex_file, 'r') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            # Skip the HALT instruction itself (jal x0, 0 = 0x0000006f)
            hex_part = line.split('//')[0].strip().lower()
            if hex_part == '0000006f':
                continue
            instrs.append(line)
    return instrs


def write_subset_hex(instrs, n, out_path):
    """Write first n instructions + HALT to out_path."""
    with open(out_path, 'w') as f:
        for i in range(n):
            f.write(instrs[i] + '\n')
        f.write(HALT_INSTR + '\n')


def run_simulation(test_name, uvm_tb_dir):
    """Run make run and parse CPU_RF, FPU_RF, D-Cache results."""
    env = os.environ.copy()
    env['UVM_TB_DIR'] = uvm_tb_dir

    cmd = ['make', 'run', f'test_name={test_name}']
    r = subprocess.run(cmd, cwd=SIM_DIR, capture_output=True, text=True, env=env,
                       timeout=120)
    output = r.stdout + r.stderr

    cpu_pass_m  = re.search(r'CPU RF\s*:\s*PASS=(\d+)\s*/\s*(\d+)\s*\|\s*FAIL=(\d+)', output)
    fpu_pass_m  = re.search(r'FPU RF\s*:\s*PASS=(\d+)\s*/\s*(\d+)\s*\|\s*FAIL=(\d+)', output)
    dc_pass_m   = re.search(r'D-Cache\s*:\s*PASS=(\d+)\s*/\s*(\d+)\s*\|\s*FAIL=(\d+)', output)

    cpu_pass = int(cpu_pass_m.group(1)) if cpu_pass_m else -1
    cpu_fail = int(cpu_pass_m.group(3)) if cpu_pass_m else -1
    fpu_pass = int(fpu_pass_m.group(1)) if fpu_pass_m else -1
    fpu_fail = int(fpu_pass_m.group(3)) if fpu_pass_m else -1
    dc_pass  = int(dc_pass_m.group(1))  if dc_pass_m  else -1
    dc_fail  = int(dc_pass_m.group(3))  if dc_pass_m  else -1

    # Extract individual FAIL details
    cpu_fail_details = re.findall(r'FAIL x(\d+)\s*\|\s*DUT=(0x[0-9a-fA-FxX]+)\s*\|\s*EXP=(0x[0-9a-fA-FxX]+)', output)
    dc_fail_details  = re.findall(r'FAIL mem\[(\d+)\]\s*\|\s*DUT=(0x[0-9a-fA-FxX]+)\s*\|\s*EXP=(0x[0-9a-fA-FxX]+)', output)

    return {
        'cpu_pass': cpu_pass, 'cpu_fail': cpu_fail,
        'fpu_pass': fpu_pass, 'fpu_fail': fpu_fail,
        'dc_pass':  dc_pass,  'dc_fail':  dc_fail,
        'cpu_fail_details': cpu_fail_details,
        'dc_fail_details':  dc_fail_details,
        'output': output,
    }


def main():
    parser = argparse.ArgumentParser(description='Incremental instruction debugger')
    parser.add_argument('--hex',   type=str, default=IMEM_HEX, help='Path to imem.hex')
    parser.add_argument('--start', type=int, default=1,        help='Start from N-th instruction (1-based)')
    parser.add_argument('--end',   type=int, default=0,        help='End at N-th instruction (0=all)')
    parser.add_argument('--test',  type=str, default='demo_test', help='UVM test name')
    parser.add_argument('--stop-on-fail', action='store_true', help='Stop at first failure')
    parser.add_argument('--uvm-dir', type=str, default=None,   help='UVM_TB_DIR override')
    args = parser.parse_args()

    uvm_dir = args.uvm_dir or TB_DIR

    # Backup original hex file FIRST before reading
    shutil.copy2(IMEM_HEX, IMEM_BAK)

    # Read all instructions from the BACKUP (so even if we crash, backup is safe)
    all_instrs = read_instructions(IMEM_BAK)
    total = len(all_instrs)
    if total == 0:
        print("ERROR: No instructions found in", args.hex)
        shutil.copy2(IMEM_BAK, IMEM_HEX)
        os.remove(IMEM_BAK)
        sys.exit(1)

    end_n   = args.end if args.end > 0 else total
    start_n = max(1, args.start)
    end_n   = min(end_n, total)

    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    log_file  = os.path.join(SIM_DIR, f"bisect_{timestamp}.log")

    print(f"\n{'='*72}")
    print(f"  INSTRUCTION BISECT DEBUGGER")
    print(f"  Source: {args.hex}  ({total} instructions)")
    print(f"  Range:  instr #{start_n} -> #{end_n}")
    print(f"  Log:    {log_file}")
    print(f"{'='*72}\n")

    results = []
    first_cpu_fail_at = None
    first_dc_fail_at  = None

    try:
        with open(log_file, 'w', encoding='utf-8') as lf:
            lf.write(f"Bisect started: {timestamp}\n")
            lf.write(f"Source: {args.hex}  ({total} instructions)\n\n")

            for n in range(start_n, end_n + 1):
                # Extract instruction disassembly from comment
                instr_line = all_instrs[n-1]
                hex_part = instr_line.split('//')[0].strip()
                comment  = instr_line.split('//')[-1].strip() if '//' in instr_line else ''

                print(f"[{n:3d}/{end_n}] {hex_part}  {comment:30s}  ", end='', flush=True)

                # Write subset hex
                write_subset_hex(all_instrs, n, IMEM_HEX)

                # Run simulation
                try:
                    sim = run_simulation(args.test, uvm_dir)
                except subprocess.TimeoutExpired:
                    print("TIMEOUT")
                    lf.write(f"[{n:3d}] {hex_part} {comment} -> TIMEOUT\n")
                    results.append({'n': n, 'status': 'TIMEOUT', 'instr': comment})
                    if args.stop_on_fail:
                        break
                    continue

                cpu_ok = sim['cpu_fail'] == 0
                fpu_ok = sim['fpu_fail'] == 0
                dc_ok  = sim['dc_fail']  == 0
                all_ok = cpu_ok and fpu_ok and dc_ok

                status = "PASS" if all_ok else "FAIL"

                # Build result line
                parts = []
                if not cpu_ok:
                    parts.append(f"CPU_RF={sim['cpu_pass']}/32")
                if not fpu_ok:
                    parts.append(f"FPU_RF={sim['fpu_pass']}/32")
                if not dc_ok:
                    parts.append(f"DC={sim['dc_pass']}/128")

                if all_ok:
                    print(f"PASS  (CPU=32 FPU=32 DC=128)")
                else:
                    fail_info = '  '.join(parts)
                    print(f"FAIL  ({fail_info})")

                # Track first failures
                if not cpu_ok and first_cpu_fail_at is None:
                    first_cpu_fail_at = n
                    for reg, dut, exp in sim['cpu_fail_details']:
                        print(f"         x{reg}: DUT={dut} EXP={exp}")
                if not dc_ok and first_dc_fail_at is None:
                    first_dc_fail_at = n
                    for idx, dut, exp in sim['dc_fail_details']:
                        print(f"         mem[{idx}]: DUT={dut} EXP={exp}")

                results.append({
                    'n': n, 'status': status, 'instr': comment,
                    'cpu_pass': sim['cpu_pass'], 'cpu_fail': sim['cpu_fail'],
                    'fpu_pass': sim['fpu_pass'], 'fpu_fail': sim['fpu_fail'],
                    'dc_pass': sim['dc_pass'], 'dc_fail': sim['dc_fail'],
                    'cpu_fail_details': sim['cpu_fail_details'],
                    'dc_fail_details': sim['dc_fail_details'],
                })

                lf.write(f"[{n:3d}] {hex_part} {comment:30s} -> {status}  "
                         f"CPU={sim['cpu_pass']}/32  FPU={sim['fpu_pass']}/32  "
                         f"DC={sim['dc_pass']}/128\n")

                if not all_ok:
                    for reg, dut, exp in sim['cpu_fail_details']:
                        lf.write(f"      CPU FAIL x{reg}: DUT={dut} EXP={exp}\n")
                    for idx, dut, exp in sim['dc_fail_details']:
                        lf.write(f"      DC  FAIL mem[{idx}]: DUT={dut} EXP={exp}\n")
                    
                    # Dump full output for debugging
                    dump_file = os.path.join(SIM_DIR, f"fail_output_instr_{n}.log")
                    with open(dump_file, "w") as f:
                        f.write(sim['output'])
                    lf.write(f"      [!] Full output dumped to {dump_file}\n")


                if args.stop_on_fail and not all_ok:
                    print(f"\n  Stopped at instruction #{n} (--stop-on-fail)")
                    break

    finally:
        # ALWAYS restore original hex, even on crash
        if os.path.exists(IMEM_BAK):
            shutil.copy2(IMEM_BAK, IMEM_HEX)
            os.remove(IMEM_BAK)

    # Print summary
    print(f"\n{'='*72}")
    print(f"  BISECT SUMMARY")
    print(f"{'='*72}")

    pass_count = sum(1 for r in results if r['status'] == 'PASS')
    fail_count = sum(1 for r in results if r['status'] == 'FAIL')
    total_runs = len(results)

    print(f"  Total runs: {total_runs}  |  PASS: {pass_count}  |  FAIL: {fail_count}")

    if first_cpu_fail_at:
        r = next(r for r in results if r['n'] == first_cpu_fail_at)
        print(f"\n  [!] First CPU_RF failure at instruction #{first_cpu_fail_at}: {r['instr']}")
        for reg, dut, exp in r['cpu_fail_details']:
            print(f"    x{reg}: DUT={dut}  EXP={exp}")

    if first_dc_fail_at:
        r = next(r for r in results if r['n'] == first_dc_fail_at)
        print(f"\n  [!] First D-Cache failure at instruction #{first_dc_fail_at}: {r['instr']}")
        for idx, dut, exp in r['dc_fail_details']:
            print(f"    mem[{idx}]: DUT={dut}  EXP={exp}")

    if pass_count == total_runs:
        print(f"\n  All {total_runs} incremental tests passed!")

    print(f"\n  Log saved to: {log_file}")
    print(f"  Original imem.hex restored.")
    print(f"{'='*72}")


if __name__ == '__main__':
    main()
