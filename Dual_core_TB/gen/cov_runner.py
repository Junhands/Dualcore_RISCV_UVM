#!/usr/bin/env python3
import subprocess, sys, argparse, os

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runs', type=int, default=1)
    parser.add_argument('--num', type=int, default=50)
    parser.add_argument('--vsim', type=str, required=True)
    parser.add_argument('--top', type=str, required=True)
    parser.add_argument('--test', type=str, required=True)
    parser.add_argument('--do', type=str, default='sim.do')
    args = parser.parse_args()

    for i in range(1, args.runs + 1):
        print(f"\n--- COVERAGE RUN {i}/{args.runs} ---")
        
        # 1. Sinh lệnh
        subprocess.run([sys.executable, "../gen/riscv_gen.py", "--seed", str(i), "--num", str(args.num), "--output", "../mem/imem.hex"])
        
        # 2. Chạy Vsim và lưu ucdb
        ucdb_file = f"run_{i}.ucdb"
        do_cmd = f"coverage save -onexit {ucdb_file}; run -all; exit"
        
        vsim_cmd = args.vsim.split() + ["-c", args.top, "-do", do_cmd, f"+UVM_TESTNAME={args.test}"]
        subprocess.run(vsim_cmd, cwd="../sim")

if __name__ == '__main__':
    main()