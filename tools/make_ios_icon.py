#!/usr/bin/env python3
"""Regenerate the required iOS icon sizes from the approved Oblivios master icon.

The master is ios/AppIcon1024x1024.png. This script does not extract or
redistribute any original game executable resources.
"""
import argparse
from pathlib import Path
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
SIZES={
    "AppIcon60x60@2x.png":120,
    "AppIcon60x60@3x.png":180,
    "AppIcon76x76.png":76,
    "AppIcon76x76@2x.png":152,
    "AppIcon83.5x83.5@2x.png":167,
}
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--master",default=str(ROOT/"ios/AppIcon1024x1024.png"))
    ap.add_argument("--out-dir",default=str(ROOT/"ios"))
    args=ap.parse_args()
    master=Image.open(args.master).convert("RGB")
    if master.size!=(1024,1024):
        raise SystemExit(f"Master icon must be 1024x1024, got {master.size}")
    out=Path(args.out_dir); out.mkdir(parents=True,exist_ok=True)
    for name,size in SIZES.items():
        master.resize((size,size),Image.Resampling.LANCZOS).save(out/name,"PNG",optimize=True)
        print(f"wrote {out/name} ({size}x{size})")
if __name__=="__main__":
    main()
