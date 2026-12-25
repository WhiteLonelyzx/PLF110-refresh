import os, sys, zipfile
root, out = sys.argv[1], sys.argv[2]
if os.path.exists(out): os.remove(out)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for dirpath, dirnames, filenames in os.walk(root):
        for fn in sorted(filenames):
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, root).replace(os.sep, "/")
            z.write(full, rel)
print("entries:", len(zipfile.ZipFile(out).namelist()))
z2 = zipfile.ZipFile(out)
bad = [n for n in z2.namelist() if "\\" in n]
raw = open(out,"rb").read()
print("bad_entries:", bad)
print("raw backslash ko count:", raw.count(b"ko\\"), " raw slash ko count:", raw.count(b"ko/"))
