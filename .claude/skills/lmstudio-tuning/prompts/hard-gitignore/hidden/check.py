"""Compare ignored() with `git check-ignore` itself. Run from the work folder; prints CHECKS passed/total."""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.getcwd())
CASES = [
    (["# note", "", "a.txt"], ["a.txt", "# note", "b.txt"]), ([r"\#x", r"\!y"], ["#x", "!y", "x"]),
    (["foo   "], ["foo", "foo   "]), (["foo\\ "], ["foo ", "foo"]),
    (["doc/*.txt"], ["doc/a.txt", "doc/x/a.txt", "z/doc/a.txt"]), (["a/b"], ["a/b", "x/a/b", "a/b/c"]),
    (["**/foo"], ["foo", "a/foo", "a/b/foo/x"]), (["**/foo/bar"], ["foo/bar", "a/foo/bar", "foo/x/bar"]),
    (["abc/**"], ["abc/x", "abc/x/y", "abc/", "z/abc/x"]), (["a/**/b"], ["a/b", "a/x/b", "a/x/y/b", "a/xb"]),
    (["foo**bar"], ["fooxbar", "foo/bar", "q/fooxxbar"]), (["a?c"], ["abc", "a/c", "ac"]),
    (["[a-c]x"], ["ax", "dx", "b/x"]), (["[!a-c]x"], ["ax", "dx"]), (["[^a]x"], ["ax", "bx"]), (["[]-]x"], ["]x", "-x", "ax"]),
    (["*", "!*/", "!*.py"], ["a.py", "a.txt", "d/a.py", "d/", "d/a.txt"]), (["logs/", "!logs/keep.txt"], ["logs/keep.txt", "logs/"]),
    (["logs/*", "!logs/keep.txt"], ["logs/keep.txt", "logs/a.txt", "logs/keep.txt/x"]), (["/a/*", "!/a/b/"], ["a/b/", "a/b/c", "a/c/d"]),
    (["node_modules"], ["node_modules/", "x/node_modules/y/z", "node_modules2"]), (["foo/"], ["foo/", "a/foo/", "a/foo", "a/foo/x"]),
    (["/foo/"], ["foo/", "a/foo/"]), (["*.a", "!lib.a", "lib.a"], ["lib.a"]), (["a\\*b"], ["a*b", "axb"]), (["*.[oa]"], ["x.o", "x.a", "x.c", "d/x.o"]),
    (["foo/*"], ["foo/x", "foo/x/y", "a/foo/x"]), (["**"], ["a", "a/b"]), (["a/"], ["a/b/c/d"]), (["!x", "x"], ["x"]), (["x", "!x"], ["x", "x/y"]),
    (["Foo"], ["foo", "Foo"]), (["a.c"], ["abc", "a.c"]), (["(x)+"], ["(x)+", "x"]), (["*/foo"], ["foo", "a/foo", "a/b/foo"]), (["foo/**/"], ["foo/a/", "foo/a", "foo/a/b"]),
]


def truth(patterns, paths):
    out = {}
    for p in paths:                       # one repository per path: a path can be a file in one case and a folder in the next
        with tempfile.TemporaryDirectory() as d:
            env = {"PATH": os.environ["PATH"], "HOME": d, "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null"}
            subprocess.run(["git", "init", "-q", d], check=True, env=env)
            subprocess.run(["git", "-C", d, "config", "core.ignorecase", "false"], check=True, env=env)
            open(os.path.join(d, ".gitignore"), "w").write("\n".join(patterns) + "\n")
            full = os.path.join(d, p)
            os.makedirs(full if p.endswith("/") else os.path.dirname(full) or d, exist_ok=True)
            if not p.endswith("/"):
                open(full, "w").close()
            r = subprocess.run(["git", "-C", d, "check-ignore", "-q", "--no-index", "--", p.rstrip("/")], env=env)
            assert r.returncode in (0, 1), (patterns, p)
            out[p] = r.returncode == 0
    return out


from concurrent.futures import ThreadPoolExecutor
with ThreadPoolExecutor(8) as pool:
    answers = list(pool.map(lambda c: truth(*c), CASES))
ok = n = 0
try:
    from ignore import ignored
except Exception as e:
    ignored = None; print("import failed:", e)
for (pats, paths), want in zip(CASES, answers):
    for p in paths:
        n += 1
        try:
            good = ignored is not None and bool(ignored(list(pats), p.rstrip("/"), p.endswith("/"))) == want[p]
        except Exception:
            good = False
        ok += good
        if not good: print("wrong:", pats, repr(p), "git says", want[p])
print(f"CHECKS {ok}/{n}")
