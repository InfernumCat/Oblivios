# Oblivios 0.6 - Build 36

DXVK + MoltenVK, ARM64 iOS, minimum iOS 27.0.

## Package
- Unsigned IPA: `Oblivios-0.6-36-dxvk-moltenvk-unsigned.ipa`
- SHA-256: `12468a49a0cca2e3946fffad03bc43856c9d33fb0d8dd71275bf2a4b642fee16`
- Size: 80,831,979 bytes

## Changes
- Reverted the Build 33-35 renderer experiments to the known-good Build 32 DXVK/MoltenVK graphics path.
- Added a DirectSound spatial-audio guard for invalid listener / 3D-buffer coordinates and non-finite mixer samples.
- Kept DXMT disabled in this release.

## Verification
- Windows ARM64 iOS build: passed.
- IPA ZIP integrity and Mach-O checks: passed.
- Physical iPhone runtime: not yet tested.
- Audio: not yet confirmed fixed.

The IPA is unsigned and requires signing before installation. Provide your own legally obtained Oblivion game files.