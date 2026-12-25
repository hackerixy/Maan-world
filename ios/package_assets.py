import json, pathlib, urllib.request, hashlib
root = pathlib.Path("ios/BundledAssets")
root.mkdir(parents=True, exist_ok=True)
def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent":"MaanWorld-build/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r: return r.read()
def save(path, url, md5=None, sha256=None, byte_count=None):
    data = fetch(url)
    if not data or (md5 and hashlib.md5(data).hexdigest() != md5): raise ValueError(path)
    if byte_count is not None and len(data) != byte_count: raise ValueError(f"Unexpected byte count for {path}: {len(data)}")
    if sha256 and hashlib.sha256(data).hexdigest().lower() != sha256.lower(): raise ValueError(f"SHA-256 mismatch: {path}")
    if path.endswith(".glb") and data[:4] != b"glTF": raise ValueError("Invalid GLB: "+path)
    dest = root / path
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(data)
integrity = json.loads(pathlib.Path("ios/asset-integrity.json").read_text())
for path,url in json.loads(pathlib.Path("ios/asset-sources.json").read_text()):
    expected = integrity.get(path, {})
    save(path, url, sha256=expected.get("sha256"), byte_count=expected.get("bytes"))
for name in ["grass_ground","asphalt_02","concrete_pavement_02"]:
    for m in ["diff","nor_gl","rough"]:
        f=f"{name}_{m}_1k.jpg"
        save("Textures/"+f,f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{name}/{f}")
# Higher resolution CC0 road and pavement maps for close-up street views.
# Keep 1k maps as a fallback for lower-memory devices.
for name in ["asphalt_02", "concrete_pavement_02"]:
    for m in ["diff", "nor_gl", "rough"]:
        f = f"{name}_{m}_2k.jpg"
        save("Textures/" + f, f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{name}/{f}")
for slug in ["Barrel_01","Barrel_02","wooden_crate_01","wooden_crate_02","modular_chainlink_fence","plastic_crate_01","plastic_crate_02"]:
    info=json.loads(fetch("https://api.polyhaven.com/files/"+slug))["gltf"]["1k"]["gltf"]
    base="WorldAssets/PolyHaven/"+slug+"/"
    for rel,dep in info.get("include",{}).items():
        p=pathlib.PurePosixPath(rel)
        if p.is_absolute() or ".." in p.parts: raise ValueError(rel)
        save(base+rel,dep["url"],dep.get("md5"))
    save(base+slug+".gltf",info["url"],info.get("md5"))
hdr=json.loads(fetch("https://api.polyhaven.com/files/urban_street_02"))["hdri"]["1k"]["hdr"]
save("Textures/urban_street_02_1k.hdr",hdr["url"],hdr.get("md5"))
print("Bundled assets:",sum(p.stat().st_size for p in root.rglob("*") if p.is_file()))
