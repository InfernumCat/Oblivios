# Licensing, copyright and brand assets

## Current decision

Do not apply MIT, GPL, Apache-2.0, or another blanket license to the whole repository. That would imply rights the Oblivios maintainers have not established.

## Code ownership and permission

| Material | Current status | What is required |
|---|---|---|
| Static-recompiled / game-derived code and metadata | Derived from the original Oblivion executable/game; not owned by Oblivios | Written permission/license from the relevant game rights holder before public source or binary redistribution |
| Code originating in `ttom795/Oblivion_Android` | Upstream repository has no identified license granting reuse | Obtain explicit license/permission from the upstream author; attribution alone is not a license |
| Oblivios iOS-specific glue and original modifications | Mixed into a repository containing upstream and game-derived material; not yet audited file-by-file | Separate and document files authored solely by the project, then license those files only after authorship/contributor rights are confirmed |
| Third-party libraries | Each component has its own license | Preserve license texts and notices; follow each component's redistribution conditions |
| Original Oblivios app icon | Newly created abstract portal artwork, not based on Oblivion artwork or logo | Copyright reserved by project maintainer; no separate reuse license granted yet |
| Game assets, cover art, official logos, UI artwork | Belong to their respective rights holders | Do not include in source, app icon, screenshots, IPA or release assets without permission |

## Excluded original game materials

The public repository must not contain original game files or assets: executable/DLL files, `Data/` content, ESM/ESP/BSA archives, textures, meshes, audio, video, saves, or screenshots containing game artwork unless separately authorized. These are supplied locally by the user from their own lawful copy.

The output of the static recompilation pipeline (`gen/` and `analysis/`) is created locally from user-supplied game binaries. It is ignored by Git and is not included in the public source tree. Do not commit or distribute that generated output. Because the locally built IPA includes compiled game-derived code, do not publish the IPA as a release asset unless the relevant rights have been cleared.

The repository is intended to provide the iOS adaptation, build integration, and dependency sources/notices, not a copy or redistribution of the game. This separation reduces included copyrighted material; it does not itself establish permission to publish every upstream or reverse-engineering component.

## Upstream attribution

The project is an unofficial iOS adaptation of the Android static-recompilation project [`ttom795/Oblivion_Android`](https://github.com/ttom795/Oblivion_Android). The upstream README's Legal section says not to redistribute anything produced from the game or game files. This attribution identifies the upstream source; it does not assert that the upstream code is open source or that permission has been granted.

## Trademark and non-affiliation

Oblivios is an independent, unofficial project. It is not affiliated with, endorsed by, sponsored by, or approved by Bethesda Softworks, ZeniMax Media, or their affiliates. *The Elder Scrolls IV: Oblivion* is mentioned only to identify the game the port targets. Bethesda, ZeniMax, The Elder Scrolls and Oblivion names and marks belong to their respective owners.

Do not use Bethesda/ZeniMax logos, official Oblivion app icons, game cover art, or other brand artwork as the Oblivios app icon or project logo without express permission. ZeniMax's published brand guidelines state that its logos, icons and designs require express permission/license. The name **Oblivios** remains a separate trademark risk because it closely references the *Oblivion* mark; a disclaimer does not guarantee clearance. Before public distribution, obtain appropriate permission or choose a more distinct project/app name after a trademark review.

## Public release gate

Until the upstream author and game rights holder permissions are clarified, do not describe the repository as open source and do not distribute the IPA or generated game-derived binaries as a public release. A public GitHub repository is not itself a license. Keep distribution restricted or make the repository private if permission has not been obtained.

## References

- [GitHub: Licensing a repository](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository)
- [ZeniMax/Bethesda brand and trademark guidelines](https://documents.bethesda.net/en/legal-information)
- [Upstream source repository](https://github.com/ttom795/Oblivion_Android)
