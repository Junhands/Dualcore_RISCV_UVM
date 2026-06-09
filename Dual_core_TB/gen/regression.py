#!/usr/bin/env python3
"""
regression.py — Regression runner for Dualcore_TB_V2
=====================================================
Chạy N lần với seed ngẫu nhiên, mỗi lần tạo chương trình khác nhau.

Usage:
    cd Dualcore_TB_V2/
    python gen/regression.py --runs 20 --num 50
    python gen/regression.py --runs 10 --num 80 --hazard
    python gen/regression.py --runs 5  --num 60 --branch
"""

import subprocess
import sys
import random
import argparse
import os
import re
from datetime import datetime

SIM_DIR = os.path.join(os.path.dirname(os.path.dirname(__file__)), 'sim')
GEN_SCRIPT = os.path.join(os.path.dirname(__file__), 'riscv_gen.py')
IMEM_HEX = os.path.join(os.path.dirname(os.path.dirname(__file__)), 'mem', 'imem.hex')


def run_generator(seed, num, hazard, branch):
    cmd = [
        sys.executable, GEN_SCRIPT,
        '--seed', str(seed),
        '--num', str(num),
        '--output', IMEM_HEX,
    ]
    if hazard: cmd.append('--hazard')
    if branch: cmd.append('--branch')
    print(f"  [GEN] seed={seed}  ", end='', flush=True)
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"FAIL (generator error)")
        print(r.stderr)
        return False
    print(f"OK  ({num} instrs written)")
    return True


def run_simulation(test_name, uvm_tb_dir):
    env = os.environ.copy()
    env['UVM_TB_DIR'] = uvm_tb_dir

    cmd = ['make', 'run', f'test_name={test_name}']
    r = subprocess.run(cmd, cwd=SIM_DIR, capture_output=True, text=True, env=env)
    output = r.stdout + r.stderr

    errors   = len(re.findall(r'UVM_ERROR\s*:\s*([1-9]\d*)', output))
    fatals   = len(re.findall(r'UVM_FATAL\s*:\s*([1-9]\d*)', output))
    passed   = re.findall(r'CPU RF\s*:\s*PASS=(\d+)', output)
    fpu_pass = re.findall(r'FPU RF\s*:\s*PASS=(\d+)', output)
    dcache_pass = re.findall(r'D-Cache\s*:\s*PASS=(\d+)', output)
    axi_cov_match = re.search(r'\[axi4_coverage\]\s*AXI4 Coverage:\s*([\d\.]+)%', output)

    return {
        'returncode': r.returncode,
        'errors': errors,
        'fatals': fatals,
        'cpu_rf_pass': int(passed[0]) if passed else -1,
        'fpu_rf_pass': int(fpu_pass[0]) if fpu_pass else -1,
        'dcache_pass': int(dcache_pass[0]) if dcache_pass else -1,
        'axi_cov': float(axi_cov_match.group(1)) if axi_cov_match else -1.0,
        'output': output
    }


def main():
    parser = argparse.ArgumentParser(description='Regression runner for Dualcore_TB_V2')
    parser.add_argument('--runs',     type=int,   default=10,    help='Number of regression runs')
    parser.add_argument('--num',      type=int,   default=50,    help='Instructions per run')
    parser.add_argument('--hazard',   action='store_true',        help='Enable hazard mode')
    parser.add_argument('--branch',   action='store_true',        help='Enable branch mode')
    parser.add_argument('--test',     type=str,  default='demo_test', help='UVM test name')
    parser.add_argument('--uvm-dir',  type=str,  default=None,   help='UVM_TB_DIR (default: auto-detect)')
    args = parser.parse_args()

    uvm_dir = args.uvm_dir or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    log_file  = os.path.join(SIM_DIR, f"regression_{timestamp}.log")

    print(f"\n{'='*60}")
    print(f"  Dualcore_TB_V2 Regression")
    print(f"  Runs={args.runs}  InstrPerRun={args.num}")
    print(f"  hazard={'ON' if args.hazard else 'off'}  branch={'ON' if args.branch else 'off'}")
    print(f"  Log: {log_file}")
    print(f"{'='*60}\n")

    results = []
    with open(log_file, 'w') as lf:
        lf.write(f"Regression started: {timestamp}\n\n")

        for run_i in range(args.runs):
            seed = random.randint(0, 2**31)
            print(f"[RUN {run_i+1:03d}/{args.runs}] ", end='', flush=True)

            ok = run_generator(seed, args.num, args.hazard, args.branch)
            if not ok:
                results.append({'seed': seed, 'status': 'GEN_FAIL'})
                continue

            print(f"  [SIM] running...", end='', flush=True)
            sim = run_simulation(args.test, uvm_dir)

            if sim['fatals'] > 0 or sim['returncode'] != 0:
                status = 'FATAL'
            elif sim['errors'] > 0:
                status = 'FAIL'
            elif sim['cpu_rf_pass'] == 32:
                status = 'PASS'
            else:
                status = 'PARTIAL'

            print(f"  -> {status}  (CPU_RF={sim['cpu_rf_pass']}/32  FPU_RF={sim['fpu_rf_pass']}/32  DC={sim['dcache_pass']}/128  AXI_COV={sim['axi_cov']}%)")
            results.append({'seed': seed, 'status': status,
                            'cpu_rf': sim['cpu_rf_pass'], 'fpu_rf': sim['fpu_rf_pass'],
                            'dcache': sim['dcache_pass'], 'axi_cov': sim['axi_cov']})

            lf.write(f"[RUN {run_i+1}] seed={seed}  status={status}  "
                     f"cpu={sim['cpu_rf_pass']}/32  fpu={sim['fpu_rf_pass']}/32  "
                     f"dc={sim['dcache_pass']}/128  axi_cov={sim['axi_cov']}%\n")
            if status in ('FAIL','FATAL'):
                lf.write(f"--- SIM OUTPUT ---\n{sim['output']}\n---\n\n")

        # Summary
        total = len(results)
        passed = sum(1 for r in results if r['status'] == 'PASS')
        failed = sum(1 for r in results if r['status'] in ('FAIL','FATAL'))
        partial= sum(1 for r in results if r['status'] == 'PARTIAL')

        print(f"\n{'='*60}")
        print(f"  REGRESSION COMPLETE")
        print(f"  PASS={passed}  FAIL={failed}  PARTIAL={partial} / {total}")
        print(f"{'='*60}")

        if failed:
            print(f"\n  FAILED seeds:")
            for r in results:
                if r['status'] in ('FAIL','FATAL'):
                    print(f"    seed={r['seed']}  cpu={r.get('cpu_rf',-1)}/32  dc={r.get('dcache',-1)}/128  axi={r.get('axi_cov',-1.0)}%")

        lf.write(f"\n=== SUMMARY ===\nPASS={passed}  FAIL={failed}  PARTIAL={partial} / {total}\n")


if __name__ == '__main__':
    main()
