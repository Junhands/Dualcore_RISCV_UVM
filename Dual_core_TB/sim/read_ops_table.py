#!/usr/bin/env python3
"""Read ops table.xlsx and dump all sheets as CSV-like text."""
import openpyxl
import sys
import io

# Force UTF-8 output
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')

xlsx_path = r'd:\VivadoDesigns\Dualcore\Dual_core\include\ops table.xlsx'
wb = openpyxl.load_workbook(xlsx_path, read_only=True, data_only=True)

for sheet_name in wb.sheetnames:
    ws = wb[sheet_name]
    print(f"\n{'='*80}")
    print(f"SHEET: {sheet_name}")
    print(f"{'='*80}")
    for row in ws.iter_rows(values_only=True):
        cells = [str(c) if c is not None else '' for c in row]
        print(' | '.join(cells))

wb.close()
