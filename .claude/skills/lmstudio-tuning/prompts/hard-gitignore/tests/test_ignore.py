import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from ignore import ignored

assert ignored(["*.log"], "a/b/x.log")
assert not ignored(["*.log"], "a/b/x.txt")
assert ignored(["build/"], "build/out.o")
assert not ignored(["build/"], "build")
assert not ignored(["*.log", "!keep.log"], "keep.log")
assert ignored(["/top.txt"], "top.txt")
assert not ignored(["/top.txt"], "sub/top.txt")
print("ok")
