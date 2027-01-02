import re


def _compile(pat):
    out, i, n = "", 0, len(pat)
    while i < n:
        c = pat[i]
        if c == "*":
            j = i
            while j < n and pat[j] == "*": j += 1
            stars, before, after = j - i, i == 0 or pat[i - 1] == "/", j == n or pat[j] == "/"
            if stars == 2 and before and after:
                if j == n: out += ".+"; i = j
                else: out += "(?:.*/)?"; i = j + 1
            else: out += "[^/]*"; i = j
        elif c == "?": out += "[^/]"; i += 1
        elif c == "[":
            j = i + 1
            neg = j < n and pat[j] in "!^"
            if neg: j += 1
            k = j + 1 if j < n and pat[j] == "]" else j
            while k < n and pat[k] != "]": k += 2 if pat[k] == "\\" else 1
            if k >= n: return None
            body = pat[j:k].replace("[", "\\[")
            if body.startswith("]"): body = "\\" + body
            out += "(?!/)[" + ("^" if neg else "") + body + "]"; i = k + 1
        elif c == "\\":
            if i + 1 >= n: return None
            out += re.escape(pat[i + 1]); i += 2
        else: out += re.escape(c); i += 1
    return re.compile(out + r"\Z", re.S)


def _rules(patterns):
    for line in patterns:
        line = line.rstrip("\n")
        while line.endswith(" ") and not line.endswith("\\ "): line = line[:-1]
        if not line or line[0] == "#": continue
        neg = line[0] == "!"
        if neg: line = line[1:]
        only_dir = line.endswith("/")
        if only_dir: line = line[:-1]
        anchored = "/" in line
        line = line[1:] if line.startswith("/") else line
        rx = _compile(line)
        if line and rx: yield neg, only_dir, anchored, rx


def ignored(patterns, path, is_dir=False):
    rules, parts = list(_rules(patterns)), path.strip("/").split("/")
    for i in range(1, len(parts) + 1):
        here, folder = "/".join(parts[:i]), i < len(parts) or is_dir
        for neg, only_dir, anchored, rx in reversed(rules):
            if only_dir and not folder: continue
            if rx.match(here if anchored else parts[i - 1]):
                if not neg: return True
                break
    return False
