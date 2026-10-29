#!/usr/bin/env python3
"""Adapta o projeto para o build com xtool no Linux.

Roda SOMENTE no job build-linux, na cópia do checkout do runner.
Nada é commitado, então o build no macOS (Xcode) não muda.
"""
from pathlib import Path
import re
import sys


def replace(text, old, new, where):
    if old not in text:
        sys.exit(f"::error::patch_linux: '{old}' não encontrado em {where}")
    return text.replace(old, new, 1)


# 1. Package.swift
pkg = Path("Package.swift")
s = pkg.read_text()
# .v18 exige tools 6.0; a forma em string funciona no 5.10 e mantém o modo Swift 5
s = replace(s, ".iOS(.v18)", '.iOS("18.0")', pkg)
# Sem actool no Linux, e o app lê fontes/traduções de Bundle.main:
# tira os recursos do SwiftPM e deixa o xtool copiá-los para a raiz do .app
s, n = re.subn(r",\s*resources:\s*\[[^\]]*\]", "", s)
if n != 1:
    sys.exit("::error::patch_linux: bloco 'resources' não encontrado em Package.swift")
res = Path("Lune/Resources")
lprojs = sorted(p.name for p in res.glob("*.lproj"))
excluded = ["Assets.xcassets", "Fonts", *lprojs]
s = replace(s, '"Resources/Info.plist"',
            ",\n                ".join(f'"Resources/{x}"' for x in ["Info.plist", *excluded]), pkg)
pkg.write_text(s)

# 2. xtool.yml: recursos na raiz do bundle
files = [f"Lune/Resources/{x}" for x in lprojs]
files += sorted(p.as_posix() for p in (res / "Fonts").glob("*.ttf"))
yml = Path("xtool.yml")
y = yml.read_text().rstrip("\n")
if re.search(r"^resources:", y, re.M):
    sys.exit("::error::patch_linux: xtool.yml já tem 'resources'; junte as listas no script")
yml.write_text(y + "\nresources:\n" + "".join(f"  - {f}\n" for f in files))

# 3. Info.plist: o xtool não expande variáveis do Xcode
plist = Path("Lune/Resources/Info.plist")
p = plist.read_text()
for var, value in {
    "$(DEVELOPMENT_LANGUAGE)": "en",
    "$(EXECUTABLE_NAME)": "Lune",
    "$(PRODUCT_BUNDLE_IDENTIFIER)": "com.demonlab.lune",
    "$(PRODUCT_NAME)": "Lune",
}.items():
    p = replace(p, var, value, plist)
plist.write_text(p)

print("Patch Linux aplicado.")
