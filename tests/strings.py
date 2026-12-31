#!/usr/bin/env python3
"""Checks that every Vietnamese text of the interface has its English, and that none is shown without being looked up.
Usage: tests/strings.py [--list]"""
import glob, os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
VI = re.compile("[à-ỹÀ-ỸđĐ]")
# what looks its text up by itself (SwiftUI), besides L(...)
LOOKS = re.compile(r'(?:\bL|\bText|\bButton|\bToggle|\bPicker|\bLabel|\bTextField|\.alert|\.help|prompt:|\.accessibilityLabel|point\("[a-z.0-9]+",(?: "(?:[^"\\]|\\.)*",)?)\(?\s*$')
# stored names, notes files and other things that are not interface
# Vietnamese without accents
PLAIN = {"Ghi", "Micro", "Model Claude"}
DATA = {"Tôi", "Người khác", "Ghi âm", "Tiếng Việt", "Việt", "Español", "Cuộc họp"}

def literals(src):
    """(position, text) of string literals, interpolations included as \\(...)."""
    i, n = 0, len(src)
    while i < n:
        if src.startswith("//", i): i = src.find("\n", i); i = n if i < 0 else i; continue
        if src.startswith('"""', i): i = src.index('"""', i + 3) + 3; continue
        if src[i] == '"':
            start, i = i, i + 1
            while src[i] != '"':
                if src[i] == "\\" and src[i + 1] == "(":
                    depth, i = 1, i + 2
                    while depth:
                        if src[i] == '"':
                            i += 1
                            while src[i] != '"': i += 2 if src[i] == "\\" else 1
                        depth += {"(": 1, ")": -1}.get(src[i], 0); i += 1
                else: i += 2 if src[i] == "\\" else 1
            i += 1
            yield start, src[start + 1:i - 1]
        else: i += 1

def key(t):
    out, i = "", 0
    while i < len(t):
        if t.startswith("\\(", i):
            depth, j = 1, i + 2
            while depth: depth += {"(": 1, ")": -1}.get(t[j], 0); j += 1
            e = t[i + 2:j - 1]
            out += "%lld" if re.fullmatch(r"Int\(.*\)|s|page \+ 1|found\.count|\w+\.count", e) else "%@"
            i = j
        else: out += t[i]; i += 1
    return out.replace("\\n", "\n").replace('\\"', '"')

table = {}
NESTED = re.compile(r'\bL\("((?:[^"\\]|\\.)*)"\)')
for m in re.finditer(r'^"((?:[^"\\]|\\.)*)" = "((?:[^"\\]|\\.)*)";$', open("app/en.lproj/Localizable.strings").read(), re.M) if os.path.exists("app/en.lproj/Localizable.strings") else []:
    table[m[1].replace("\\n", "\n").replace('\\"', '"')] = m[2]
used, bare = {}, []
for f in sorted(glob.glob("app/*.swift")):
    src = open(f).read()
    for at, t in literals(src):
        line = src.count("\n", 0, at) + 1
        whole = src[src.rfind("\n", 0, at) + 1:src.find("\n", at)]
        look = LOOKS.search(src[max(0, at - 260):at]) or re.search(r'\bL\([^"]*$', src[max(0, at - 20):at])
        if look and (VI.search(t) or t in PLAIN): used[key(t)] = f"{f}:{line}"
        elif VI.search(NESTED.sub("", t)) and t not in DATA and not f.endswith("Library.swift") and "not interface" not in whole and "Log.write" not in whole: bare.append(f"{f}:{line}: {t[:90]}")
for f in glob.glob("app/*.swift"):
    for m in NESTED.finditer(open(f).read()):
        if VI.search(m[1]): used.setdefault(key(m[1]), f)
if "--list" in sys.argv: print("\n".join(used)); sys.exit()
missing = [k for k in used if k not in table]
print(f"{len(used)} texts, {len(missing)} without English, {len(bare)} never looked up, {len(set(table) - set(used))} unused")
for k in missing: print("  no English:", repr(k), used[k])
for b in bare: print("  shown as is:", b)
for k in set(table) - set(used): print("  unused:", repr(k))
for k, v in table.items():
    if re.findall(r"%(?:\d\$)?(?:@|lld)", k) and sorted(re.findall(r"@|lld", re.sub(r"\d\$", "", k))) != sorted(re.findall(r"@|lld", re.sub(r"\d\$", "", v))): print("  placeholders differ:", repr(k)); missing.append(k)
sys.exit(bool(missing or bare))
