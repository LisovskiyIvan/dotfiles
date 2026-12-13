"""Patch a .glb: set skin.skeleton to the root joint if missing.

Blender's glTF exporter omits skin.skeleton; some loaders (Babylon-based
inspectors) then fail to bind the animated skeleton to the skins.
Usage: python3 patch_skeleton.py file.glb
"""

import json
import struct
import sys

path = sys.argv[1]
d = open(path, "rb").read()
assert d[:4] == b"glTF"
clen, ctype = struct.unpack("<I4s", d[12:20])
assert ctype == b"JSON"
g = json.loads(d[20 : 20 + clen])
bin_chunk = d[20 + clen :]  # length+type+payload, kept byte-identical

# parent of every node
parent = {}
for i, n in enumerate(g["nodes"]):
    for c in n.get("children", []):
        parent[c] = i

changed = False
for skin in g.get("skins", []):
    if "skeleton" in skin:
        continue
    joints = skin["joints"]
    jset = set(joints)
    roots = [j for j in joints if parent.get(j) not in jset]
    root = roots[0] if roots else joints[0]
    skin["skeleton"] = root
    changed = True
    print(
        f"skin '{skin.get('name')}': skeleton := node {root} ({g['nodes'][root].get('name')})"
    )

if not changed:
    print("nothing to patch")
    sys.exit(0)

js = json.dumps(g, separators=(",", ":")).encode()
js += b" " * ((4 - len(js) % 4) % 4)
total = 12 + 8 + len(js) + len(bin_chunk)
out = struct.pack("<4sII", b"glTF", 2, total)
out += struct.pack("<I4s", len(js), b"JSON") + js + bin_chunk
open(path, "wb").write(out)
print(f"rewritten: {path} ({len(out)} bytes)")
