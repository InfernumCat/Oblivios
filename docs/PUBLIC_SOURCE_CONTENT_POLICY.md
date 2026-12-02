# Public source content policy

Oblivios is published as an iOS adaptation and build integration, not as a redistribution of The Elder Scrolls IV: Oblivion.

Do not add or commit:

- `Oblivion.exe`, game DLLs, `Data/`, ESM/ESP/BSA files, textures, meshes, audio, video, saves, or user Documents snapshots;
- static-recompiler output in `gen/` or analysis output in `analysis/`;
- IPA files or other binaries containing compiled game-derived code;
- Bethesda/ZeniMax/Oblivion logos, cover art, or extracted game artwork.

The user supplies their own game files locally. The local generator may produce `gen/` and `analysis/` for private builds; those directories are Git-ignored and must remain out of public commits and releases.

This policy excludes game materials from the repository. It does not grant rights to upstream code or game-derived code, and it is not a substitute for permission from the relevant rights holders. See [Licensing and assets](LICENSING_AND_ASSETS.md).
