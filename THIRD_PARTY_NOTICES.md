# Third-party notices

Oblivios incorporates or references third-party code. Each dependency retains its own copyright and license; this file is an inventory, not a replacement for the license text shipped with each dependency.

| Component | Source location | License / notice |
|---|---|---|
| SDL2 | `android/app/jni/SDL2/` | zlib license; see `android/app/jni/SDL2/LICENSE.txt` |
| DXVK | `android/app/jni/dxvk/` | zlib/libpng license; included at `docs/licenses/DXVK-zlib-LICENSE.txt` (upstream copyright holders and conditions preserved) |
| MoltenVK | `third_party/MoltenVK` submodule | Apache-2.0 and any applicable upstream notices; initialize/check the submodule and include its license in distribution |
| OpenVR headers | `android/app/jni/dxvk/include/openvr/` | See `android/app/jni/dxvk/include/openvr/LICENSE` |
| Other vendored components | Their respective source directories | Inspect and include the exact license and notices before redistributing binaries or source |

**Important:** this dependency inventory does not license Oblivios' game-derived code or upstream static-recompilation code. See [`LICENSE.md`](LICENSE.md) and [`docs/LICENSING_AND_ASSETS.md`](docs/LICENSING_AND_ASSETS.md).
