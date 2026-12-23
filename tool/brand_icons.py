"""Replace generated mobile launcher icons with the original Your PDF mark."""
from pathlib import Path
import math
import struct
import zlib

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind+data)&0xffffffff)

def distance_segment(x,y,a,b,c,d):
    dx,dy=c-a,d-b
    t=max(0,min(1,((x-a)*dx+(y-b)*dy)/(dx*dx+dy*dy)))
    return math.hypot(x-a-t*dx,y-b-t*dy)

def sample(x,y):
    paper=(x>=.29 and x<=.72 and y>=.19 and y<=.81 and (y>=.35 or x<=.57 or y>=x-.22))
    # Folded upper corner is a deliberate cut instead of a generic rectangle.
    fold=x>=.57 and y<=.35 and y>=x-.22
    if paper:
        if fold: return (158,139,226)
        if any(distance_segment(x,y,a,b,c,d)<.018 for a,b,c,d in [
            (.40,.47,.62,.47),(.40,.56,.62,.56),(.40,.65,.54,.65)
        ]): return (92,69,195)
        return (243,239,255)
    return (43,36,64)

def write_icon(path):
    data=path.read_bytes()
    w,h=struct.unpack(">II",data[16:24])
    lines=[]
    for j in range(h):
        line=bytearray([0])
        for i in range(w):
            colors=[sample((i+dx)/w,(j+dy)/h) for dx,dy in ((.25,.25),(.75,.25),(.25,.75),(.75,.75))]
            line.extend(round(sum(c[k] for c in colors)/4) for k in range(3))
        lines.append(line)
    out=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))
    out+=chunk(b"IDAT",zlib.compress(b"".join(lines),9))+chunk(b"IEND",b"")
    path.write_bytes(out)

for file in list(Path("android/app/src/main/res").glob("mipmap-*/ic_launcher.png")) + list(Path("ios/Runner/Assets.xcassets/AppIcon.appiconset").glob("*.png")):
    write_icon(file)
