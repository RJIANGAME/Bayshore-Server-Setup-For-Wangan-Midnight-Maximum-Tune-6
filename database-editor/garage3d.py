"""Local WMMT6 mesh preview. No game assets, executables or scripts are installed."""
import base64
import gzip
import json
import re
import secrets
import struct
import threading
import time
import zipfile
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path


def car_directory(folder):
    root = Path(folder)
    for path in (root, root / "car", root / "data/car"):
        if (path / "car_data/playerCar").is_dir() and (path / "specification").is_dir():
            return path
    # A launcher directory can contain several levels of extracted game folders.
    for depth in range(1, 5):
        for path in root.glob("*/" * depth + "data/car"):
            if (path / "car_data/playerCar").is_dir() and (path / "specification").is_dir():
                return path
    raise ValueError("Select the WMMT6 game folder or the data/car folder.")


def catalog(root):
    cars = {}
    for file in sorted((root / "specification").glob("PLC_*_Specification.lua")):
        stem = file.name.removesuffix("_Specification.lua")
        if not re.fullmatch(r"PLC_[\w-]+", stem):
            continue
        text = file.read_text(encoding="utf-8-sig", errors="replace")
        # Read simple constants only. Never execute local Lua.
        values = dict(re.findall(r'(?m)^\s*(\w+)\s*=\s*"?([^",\r\n]+)', text))
        visual = values.get("VisualModelID", "").strip()
        if visual.isdecimal() and (root / "car_data/playerCar" / stem / (stem + ".mdl")).is_file():
            cars[stem] = {"visual": visual, "model": values.get("ModelID","").strip(),
                          "name": (values.get("CarMakerName","") + " " + values.get("CarNameFor2Dtest",stem)).strip(),
                          "spec": values}
    if not cars:
        raise ValueError("No supported player car specifications were found.")
    return cars


def match_car(cars, data):
    for field, key in (("visualModel","visual"), ("model","model")):
        candidates = [s for s, info in cars.items() if info[key] == str(data.get(field))]
        if len(candidates) == 1:
            return candidates[0]
    return None


def number(data, pos):
    return struct.unpack_from("<I", data, pos)[0]


def meshes(path):
    """Read XMD offset table and NDWD position/normal streams and triangle strips."""
    with path.open("rb") as source:
        zipped = source.read(2) == b"\x1f\x8b"
        source.seek(0)
        buf = (gzip.GzipFile(fileobj=source) if zipped else source).read(48 * 1024 * 1024)
    if not buf.startswith(b"XMD\x00001\x00") or len(buf) < 16:
        raise ValueError(f"Unsupported model file: {path.name}")
    count = number(buf, 12)
    if count > 4096 or 16 + count*4 > len(buf):
        raise ValueError("Invalid model directory")
    for i in range(count):
        start = number(buf, 16+i*4)
        end = number(buf, 20+i*4) if i+1 < count else len(buf)
        z = memoryview(buf)[start:end]
        if len(z) < 96 or z[:4] != b"NDWD":
            continue
        headers, faces, vertices, extra = struct.unpack_from("<4I", z, 16)
        idx = 48 + headers
        vtx = idx + faces
        strings = vtx + vertices + extra
        groups_end = number(z, 92)
        if strings >= len(z) or groups_end > min(idx, 48*256):
            continue
        for g in range(48, groups_end, 48):
            off = strings + number(z, g+32)
            name = bytes(z[off:off+160]).split(b"\0")[0].decode("ascii", "replace")
            first = number(z, g+44)
            total = struct.unpack_from("<H", z, g+42)[0]
            if first+48*total > idx:
                continue
            for k in range(total):
                m = first+k*48
                a, b = idx+number(z, m), vtx+number(z, m+4)
                size, fmt, uv = struct.unpack_from("<HBB", z, m+12)
                length = struct.unpack_from("<H", z, m+32)[0]
                if fmt != 6 or uv not in (0x10, 0x12):
                    continue
                stride = 24 if uv == 0x10 else 28
                if not size or a+length*2 > vtx or b+size*stride > strings:
                    continue
                points = bytearray()
                for pos in range(b, b+size*stride, stride):
                    xyz = struct.unpack_from("<3f3e",z,pos)
                    if not all(-500 < f < 500 for f in xyz):
                        break
                    uv_pair = struct.unpack_from("<2e", z, pos+stride-4)
                    points.extend(struct.pack("<8f", *xyz, *uv_pair))
                if len(points) != size*32:
                    continue
                indices = z[a:a+length*2]
                if any(value >= size and value != 65535 for value, in struct.iter_unpack("<H",indices)):
                    continue
                material = number(z, m+16)
                style = (z[material] + 256*number(z,material+32)) if material+36 <= idx else 0
                yield name, style, base64.b64encode(points).decode(), base64.b64encode(indices).decode()


def paint_maps(path):
    """Return top-level BC1 diffuse maps from the local aero texture sets."""
    if not path.is_file():
        return []
    with gzip.open(path,"rb") as stream:
        raw = stream.read(64*1024*1024)
    if not raw.startswith(b"XMD\0") or len(raw)<16:
        return []
    result = []
    for index in range(min(16, number(raw,12))):
        result.append(None)
        a = number(raw,16+index*4)
        if raw[a:a+4] != b"NTWD" or a+96 > len(raw):
            continue
        ref = a+16
        w,h = struct.unpack_from("<HH",raw,ref+20)
        start = ref+number(raw,ref+32)
        size = w*h//2
        if (raw[ref+18]==0 and 4<=w<=2048 and 4<=h<=2048 and
                size <= number(raw,ref+8) and start+size<=len(raw)):
            result[-1] = [w,h,base64.b64encode(raw[start:start+size]).decode()]
    return result


def assemble(root, stem, info, data, wheel="Stock"):
    folder = root / "car_data/playerCar" / stem
    parts = []
    for name, k, points, indices in meshes(folder / (stem+".mdl")):
        key = name.split("___")[0]
        if key.lower().startswith(stem.lower()+"_"):
            key = key[len(stem)+1:]
            family, sep, suffix = key.partition("_")
            key = family.lower() + sep + suffix.upper()
        if "BODY" in key and not key.startswith("PLC_"):
            key = "body_N"
        if key.lower().endswith("_glass"):
            key = "glass"
        if ("_L0" in key or "_L1" in key) and not key.startswith("inner"):
            continue
        if key.startswith(("body_", "inner", "glass", "light", "aero_", "bonnet_", "mirror_",
                           "rearspoiler_", "trunk_", "muffler_", "rollbar_", "numcover")):
            parts.append((key,k,points,indices,[[0,0,0]]))
    if not any(part[0].startswith(("body","aero_")) for part in parts):
        raise ValueError(f"No supported body mesh in {stem}.")
    spec = info["spec"]
    pos = root / "position/pos" / f"getTirePos_{stem}.lua"
    positions = []
    if pos.is_file():
        text = pos.read_text(encoding="ascii",errors="ignore").partition("TirePos")[2]
        positions = [[float(f) for f in group] for group in re.findall(
            r"\{\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,?\s*\}",text)[:4]]
    rims = folder / f"{stem}_STD_WHEEL.mdl"
    if wheel != "Stock" and re.fullmatch(r"SWH_[\w-]+",wheel):
        rims = root / "wheel" / (wheel+".mdl")
    if len(positions) == 4:
        if rims.is_file():
            for key,k,points,indices in meshes(rims):
                if key.endswith(("_R","_L")) and "_RUN" not in key:
                    parts.append(("rim",k,points,indices,positions[0 if key.endswith("_R") else 1::2]))
        tires = root / "tire/tire_data.mdl"
        if tires.is_file():
            for key,k,points,indices in meshes(tires):
                slots = []
                for i, location in enumerate(positions):
                    side, axle = ("L" if i%2 else "R"), ("Front" if i<2 else "Rear")
                    if key == "TIRE_{}{}_HI_{}".format(spec.get("PureWheelInc"+axle),spec.get("TireModel"+axle),side):
                        slots.append(location)
                if slots:
                    parts.append(("tire",k,points,indices,slots))
    colors = []
    palette = root / "color/playerCar" / f"{stem}_DefaultColor.lua"
    if palette.is_file():
        for group in re.findall(r"\{\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)[^\n]*bodycolor\[\s*0",palette.read_text(encoding="utf8",errors="replace")):
            colors.append("#"+"".join(f"{min(255,round(255*float(x))):02x}" for x in group))
    fields = SAVED_FIELDS
    try:
        maps = paint_maps(folder / (stem+"_AERO_SET.tex"))
    except (OSError, EOFError, struct.error):
        maps = []
    return dict(name=info["name"],code=stem,parts=parts,colors=colors,maps=maps,
                saved={key:str(data.get(key,"")) for key in fields},wheel=wheel)


SAVED_FIELDS = "aero bonnet mirror wing trunk wheel wheelColor defaultColor customColor neon visualModel model".split()


def build_pack(root, output, progress=print):
    """Write a private, data-only preview catalog. Never include a player record."""
    cars = catalog(root)
    index = {}
    temporary = output.with_suffix(".partial")
    if output.exists():
        raise FileExistsError("Choose a new file name to keep your previous pack.")
    try:
        with zipfile.ZipFile(temporary, "w", zipfile.ZIP_DEFLATED, compresslevel=2) as pack:
            for i,(stem,info) in enumerate(cars.items(),1):
                progress(f"{i}/{len(cars)}  {stem}")
                try:
                    scene = assemble(root,stem,info,{})
                except (OSError,ValueError,struct.error) as exc:
                    progress(f"Skipped {stem}: {exc}")
                    continue
                pack.writestr(stem+".json",json.dumps(scene,separators=(",",":")))
                index[stem] = {k:info[k] for k in ("visual","model","name")}
            if not index:
                raise ValueError("No supported cars to export.")
            wheels = []
            for path in sorted((root/"wheel").glob("SWH_*.mdl")):
                if not re.fullmatch(r"SWH_[\w-]+",path.stem):
                    continue
                rims = [item for item in meshes(path) if item[0].endswith(("_R","_L")) and "_RUN" not in item[0]]
                if rims:
                    pack.writestr(path.stem+".json",json.dumps(rims))
                    wheels.append(path.stem)
            pack.writestr("catalog.json",json.dumps(dict(version=1,cars=index,wheels=wheels)))
        temporary.rename(output)
    finally:
        temporary.unlink(missing_ok=True)
    return len(index),len(wheels)


def read_entry(pack,member):
    info = pack.getinfo(member)
    if info.file_size > 64*1024*1024:
        raise ValueError("Preview entry is too large.")
    return json.loads(pack.read(info))


def pack_catalog(path):
    with zipfile.ZipFile(path) as archive:
        index = read_entry(archive,"catalog.json")
        if index.get("version") != 1 or not index.get("cars"):
            raise ValueError("Unsupported preview pack.")
        return index["cars"], index["wheels"]


def pack_scene(path,stem,data,wheel):
    with zipfile.ZipFile(path) as archive:
        scene = read_entry(archive,stem+".json")
        scene["saved"] = {key:str(data.get(key,"")) for key in SAVED_FIELDS}
        if wheel != "Stock":
            rims = read_entry(archive,wheel+".json")
            locations = [part[4] for part in scene["parts"] if part[0]=="rim"]
            if not locations:
                raise ValueError("Wheel positions unavailable for this model. Choose Stock.")
            spots = sorted([p for row in locations for p in row],key=lambda p:p[0])
            scene["parts"] = [part for part in scene["parts"] if part[0]!="rim"]
            for name,k,points,indices in rims:
                scene["parts"].append(["rim",k,points,indices,spots[:2] if name.endswith("_R") else spots[-2:]])
            scene["wheel"] = wheel
        return scene


def serve(payload):
    # Only a random, short-lived loopback URL can request this one in-memory page.
    template = Path(__file__).with_name("garage3d.html").read_text(encoding="utf8")
    content = template.replace("/*SCENE*/",json.dumps(payload,ensure_ascii=True).replace("<",r"\u003c"))
    body = gzip.compress(content.encode(),compresslevel=1)
    token = "/" + secrets.token_urlsafe(24)
    class Page(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path != token or self.headers.get("Host") != address:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type","text/html; charset=utf-8")
            self.send_header("Cache-Control","no-store")
            self.send_header("Content-Encoding","gzip")
            self.send_header("Content-Length",str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            self.server.served = True
        def log_message(self,*args):
            pass
    server = HTTPServer(("127.0.0.1",0),Page)
    address = f"127.0.0.1:{server.server_port}"
    server.timeout = 1
    server.served = False
    def run():
        with server:
            until = time.monotonic()+60
            while not server.served and time.monotonic() < until:
                server.handle_request()
    threading.Thread(target=run,daemon=True).start()
    return "http://"+address+token


if __name__ == "__main__":
    import tkinter as tk
    from tkinter import filedialog, messagebox
    window = tk.Tk()
    window.withdraw()
    try:
        source = filedialog.askdirectory(title="Choose your WMMT6 game or data/car folder")
        if source:
            folder = car_directory(source)
            target = filedialog.asksaveasfilename(title="New private preview pack",initialfile="garage.wmgarage",
                                                  defaultextension=".wmgarage",filetypes=[("Bayshore Garage","*.wmgarage")])
            if target:
                count, wheels = build_pack(folder,Path(target))
                messagebox.showinfo("Preview pack ready",f"{count} models and {wheels} wheel sets. Keep this file private. On the server use Garage > 3D model > Open pack.")
    except Exception as exc:
        messagebox.showerror("Preview export failed",str(exc))
        raise SystemExit(1)
    finally:
        window.destroy()
