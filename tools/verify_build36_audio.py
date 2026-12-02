from pathlib import Path
import hashlib, plistlib, zipfile, struct

root = Path(__file__).resolve().parents[1]
ipa = root / "dist" / "Oblivios-0.6-36-dxvk-moltenvk-unsigned.ipa"
base = root / "dist" / "Oblivios-0.6-32-known-good-render-unsigned.ipa"
assert ipa.is_file(), f"missing IPA: {ipa}"
digest = hashlib.sha256(ipa.read_bytes()).hexdigest()
with zipfile.ZipFile(ipa) as z:
    bad = z.testzip()
    assert bad is None, f"ZIP CRC failure: {bad}"
    exe_path = "Payload/OblivionLauncher.app/OblivionLauncher"
    info_path = "Payload/OblivionLauncher.app/Info.plist"
    exe = z.read(exe_path)
    info = plistlib.loads(z.read(info_path))
magic = exe[:4]
assert magic == b"\xcf\xfa\xed\xfe", f"unexpected Mach-O magic {magic.hex()}"
cpu = struct.unpack("<I", exe[4:8])[0]
assert cpu == 0x0100000c, f"not ARM64: cputype=0x{cpu:08x}"
strings = exe.decode("latin1", errors="ignore")
assert "LISTENER ignored invalid position" in strings, "audio sanitizer diagnostic missing from executable"
assert "IOS BC texture fallback forced ON" not in strings, "Build35 forced BC fallback leaked into Build36"
assert "ios_scene_is_active" not in strings, "Build34 foreground GPU guard leaked into Build36"
assert info.get("CFBundleIdentifier") == "com.oblivion.port"
assert info.get("CFBundleVersion") == "36"
assert info.get("MinimumOSVersion") == "27.0"
cache = (root / "build/ios-windows-oblivios-32-dxvk/CMakeCache.txt").read_text(encoding="utf-8", errors="ignore")
assert "LB_D3D9_BACKEND_DXMT:BOOL=OFF" in cache
assert "SDL_VULKAN:BOOL=ON" in cache
assert "SDL_METAL:BOOL=OFF" in cache
print("Build36 IPA verification: PASS")
print(f"Path: {ipa}")
print(f"SHA-256: {digest}")
print(f"Size: {ipa.stat().st_size:,} bytes")
print(f"Executable: {len(exe):,} bytes; ARM64 Mach-O")
print(f"Bundle/version/min iOS: {info['CFBundleIdentifier']} {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}) / {info['MinimumOSVersion']}")
print("ZIP CRC: PASS")
print("DXVK + MoltenVK: confirmed; DXMT OFF")
print("Build34 scene guard / Build35 forced BC: absent")
print("Audio coordinate-sanitizer marker: present")
print("Physical iPhone runtime: NOT TESTED")
