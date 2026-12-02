#!/usr/bin/env python3
import argparse, hashlib, plistlib, shutil, stat, struct, zipfile
from pathlib import Path
ARM64=0x0100000c
def vtuple(n): return (n>>16,(n>>8)&255,n&255)
def macho(data):
    if data[:4]==b'\xcf\xfa\xed\xfe': endian='<'
    elif data[:4]==b'\xfe\xed\xfa\xcf': endian='>'
    else: raise ValueError('Executable is not a 64-bit Mach-O')
    _,cpu,sub,filetype,ncmds,sizeofcmds,flags,res=struct.unpack_from(endian+'IiiIIIII',data,0)
    platform=None; minimum=None; off=32
    for _ in range(ncmds):
        cmd,size=struct.unpack_from(endian+'II',data,off)
        if cmd==0x32: platform,minimum=struct.unpack_from(endian+'II',data,off+8)
        elif cmd==0x25:
            minimum,_sdk=struct.unpack_from(endian+'II',data,off+8); platform=2
        off+=size
    return cpu,platform,vtuple(minimum) if minimum is not None else None
def main():
    p=argparse.ArgumentParser()
    p.add_argument('--app',required=True,type=Path); p.add_argument('--output',required=True,type=Path)
    p.add_argument('--minimum-ios',default='27.0'); p.add_argument('--bundle-id',default='com.oblivion.port')
    p.add_argument('--version',default='0.6'); p.add_argument('--build',default='6')
    a=p.parse_args(); app=a.app.resolve(); exe=app/'OblivionLauncher'; ip=app/'Info.plist'
    if not exe.is_file() or not ip.is_file(): raise SystemExit('Incomplete .app bundle')
    d=plistlib.loads(ip.read_bytes())
    if d.get('CFBundleDisplayName') != 'Oblivios':
        raise SystemExit('Info.plist CFBundleDisplayName must be Oblivios')
    icon_names=['AppIcon60x60@2x.png','AppIcon60x60@3x.png','AppIcon76x76.png',
                'AppIcon76x76@2x.png','AppIcon83.5x83.5@2x.png','AppIcon1024x1024.png']
    icon_dir=Path(__file__).resolve().parents[1]/'ios'
    for name in icon_names:
        src=icon_dir/name
        if not src.is_file(): raise SystemExit(f'Missing iOS app icon source: {src}')
        shutil.copy2(src,app/name)
    expected={'CFBundleIdentifier':a.bundle_id,'CFBundleShortVersionString':a.version,'CFBundleVersion':a.build,'MinimumOSVersion':a.minimum_ios,'CFBundleExecutable':'OblivionLauncher'}
    for k,v in expected.items():
        if str(d.get(k,''))!=v: raise SystemExit(f'Info.plist {k}={d.get(k)!r}, expected {v!r}')
    if d.get('UIFileSharingEnabled') is not True or d.get('LSSupportsOpeningDocumentsInPlace') is not True: raise SystemExit('Documents sharing flags are missing')
    if any(x.name.lower()=='embedded.mobileprovision' for x in app.rglob('*')): raise SystemExit('Unexpected provisioning profile in unsigned app')
    cpu,platform,minimum=macho(exe.read_bytes())
    if cpu!=ARM64 or platform!=2: raise SystemExit(f'Expected ARM64 iOS Mach-O, got cpu={cpu:#x}, platform={platform}')
    required=tuple(int(x) for x in (a.minimum_ios.split('.')+['0','0'])[:3])
    if minimum is None or minimum<required: raise SystemExit(f'Mach-O minimum OS {minimum} is below {required}')
    a.output.parent.mkdir(parents=True,exist_ok=True)
    if a.output.exists(): a.output.unlink()
    with zipfile.ZipFile(a.output,'w',zipfile.ZIP_STORED) as z:
        for f in sorted(app.rglob('*')):
            # ld64.lld may leave this stale, inaccessible intermediate beside the final Mach-O.
            if f.is_file() and f.name != 'OblivionLauncher.tmp0':
                zi=zipfile.ZipInfo((Path('Payload')/app.name/f.relative_to(app)).as_posix())
                zi.create_system=3; zi.external_attr=(stat.S_IFREG|(0o755 if f==exe else 0o644))<<16
                z.writestr(zi,f.read_bytes())
    with zipfile.ZipFile(a.output) as z:
        if z.testzip(): raise SystemExit('IPA ZIP integrity test failed')
        names=z.namelist()
        if f'Payload/{app.name}/Info.plist' not in names or f'Payload/{app.name}/OblivionLauncher' not in names: raise SystemExit('IPA is missing required app files')
        missing=[f'Payload/{app.name}/{name}' for name in icon_names if f'Payload/{app.name}/{name}' not in names]
        if missing: raise SystemExit(f'IPA is missing app icons: {missing}')
        if any(n.lower().endswith('embedded.mobileprovision') for n in names): raise SystemExit('Provisioning profile unexpectedly packaged')
    h=hashlib.sha256(a.output.read_bytes()).hexdigest()
    print(f'IPA: {a.output}'); print(f'Size: {a.output.stat().st_size:,} bytes'); print(f'SHA-256: {h}')
    print(f'Mach-O: ARM64 iOS; minimum iOS {a.minimum_ios}; bundle {a.bundle_id} {a.version} ({a.build})')
    print('Signing: intentionally omitted; sign locally with Impactor')
if __name__=='__main__': main()
