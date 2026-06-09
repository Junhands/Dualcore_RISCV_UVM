import os
with open("C:\\Users\\juunh\\.gemini\\antigravity-ide\\scratch\\test_paths.log", "w") as f:
    f.write(f"SCRIPT_DIR: {os.path.dirname(os.path.abspath(__file__))}\n")
    f.write(f"CWD: {os.getcwd()}\n")
