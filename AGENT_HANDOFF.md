# OBLIVION iOS PORT — AGENT HANDOFF / ОБЯЗАТЕЛЬНО ПРОЧИТАТЬ

Этот документ — постоянная точка входа для любого ИИ-агента или разработчика, который продолжает портирование Oblivion на iOS. Прочитать целиком ДО любых действий. Это не просьба пользователю повторно вставлять промпт в чат.

## 1. Цель проекта

Портировать The Elder Scrolls IV: Oblivion на iPhone/iPad. Нужен реальный запускаемый iOS app с импортом игровых файлов в sandbox, рабочими сохранениями, SDL/UIKit lifecycle, DXVK/D3D9 через Vulkan/MoltenVK, графикой, звуком и управлением.

Нельзя выдавать синтаксическую проверку или успешную упаковку ZIP за работающую игру. Фактический запуск на устройстве пока не подтверждён.

## 2. КРИТИЧЕСКОЕ ТРЕБОВАНИЕ ПОЛЬЗОВАТЕЛЯ: САМОСТОЯТЕЛЬНАЯ ПОДПИСЬ

Пользователь устанавливает сборки самостоятельно через свой Impactor / совместимый sideload-инструмент и подписывает их своей бесплатной Apple ID-подписью (обычно 7-дневный срок).

Следовательно:
- Не использовать сертификат, Apple ID, provisioning profile или платную Developer Team сборочной машины/агента.
- Не подписывать IPA чужой разработческой подписью.
- Не включать чужие provisioning profiles, сертификаты или entitlements, привязанные к чужой Team ID.
- Подготавливать артефакт для самостоятельной подписи пользователем. Предпочтительный результат — корректно упакованная unsigned IPA, если используемый pipeline/toolchain это поддерживает; иначе явно выдавать корректный .app/архив и отдельно документировать упаковку в unsigned IPA.
- Не называть unsigned IPA непосредственно устанавливаемой: iOS-приложение должно быть подписано перед установкой. Подписывает пользователь своим инструментом.
- Не менять привычный пользователю способ установки и не требовать платный Apple Developer Account.
- Проверять структуру Payload/<AppName>.app, Info.plist, executable, ARM64, bundle ID и deployment target.
- Проверять совместимость entitlements и профиля с бесплатной подписью; не обещать, что любой entitlement поддерживается бесплатным аккаунтом.
- Бесплатная подпись обычно истекает через 7 дней. Не путать срок подписи с настройками/ограничениями конкретного sideload-инструмента.

Текущий Bundle ID из ios/Info.plist: com.oblivion.port. Minimum OS: iOS 15.0. Не менять без необходимости и не подменять чужим bundle ID.

## 3. Как работать с проектом

- Сначала исследовать текущие файлы, git diff, историю коммитов, CI и резервные копии.
- Не делать широких переписываний и не менять одновременно UIKit, SDL, DXVK, runtime и упаковку.
- Не откатывать все незакоммиченные изменения и не выполнять git reset --hard, git clean -fd, массовый checkout или удаление backup-файлов.
- Перед правкой сохранить точку восстановления и зафиксировать, какие файлы изменяются и почему.
- Сначала локализовать конкретный сбой по логу/стеку, затем делать минимальный патч.
- После каждого патча выполнить доступные проверки и показать реальные команды/результаты.
- Отделять доказанные факты от гипотез.
- Не заявлять «собрано», «исправлено», «готово к установке» без подтверждающего результата.
- Пользователь не должен снова объяснять требования к подписи, установке и структуре проекта. Этот файл — постоянная инструкция.

## 4. Текущее состояние репозитория (проверено 2026-11-24)

Путь на Windows-машине:
C:\Users\danil\Downloads\Oblivion_Android_iOS

Git:
- Branch: ios-moltenvk-experiment
- HEAD: a8203b7 (Prepare iOS storage recovery and unsigned IPA pipeline)
- HEAD subject: Prepare iOS storage recovery and unsigned IPA pipeline

На момент проверки HEAD синхронизирован с origin. Основные изменения iOS/SDL/DXVK/runtime и storage recovery закоммичены; локальные резервные копии .bak*/.diagbak остаются вне Git и не удаляются. Изменены в коммите:
- android/app/jni/SDL2/src/video/uikit/SDL_uikitappdelegate.m
- android/app/jni/SDL2/src/video/uikit/SDL_uikitwindow.m
- android/app/jni/dxvk/src/d3d9/d3d9_interface.cpp
- android/app/jni/dxvk/src/wsi/sdl2/wsi_mode_sdl2.cpp
- android/app/jni/dxvk/src/wsi/sdl2/wsi_presenter_sdl2.cpp
- ios/IOSBridge.mm
- ios/Info.plist
- ios/main.m
- runtime/main.c

Есть многочисленные untracked резервные копии .bak* и .diagbak. Их нельзя удалять до анализа и определения контрольной версии.

Основные документы:
- PORT_IOS_INVESTIGATION.md — техническая история и проверенные ограничения.
- ios/README.md — старое описание scaffold; некоторые утверждения там устарели. Сверять с текущими исходниками и CI.
- codemagic.yaml
- .github/workflows/ios-launcher.yml

## 5. Архитектура и подтверждённые технические факты

- Игровой код сгенерирован в gen/, runtime в runtime/.
- SDL2 находится в android/app/jni/SDL2.
- DXVK находится в android/app/jni/dxvk.
- D3D9 bridge/runtime связывает Oblivion с DXVK.
- iOS app entry находится в ios/main.m; UIKit file picker/sandbox bridge — ios/IOSBridge.mm.
- runtime/main.c под LB_IOS экспортирует lb_runtime_main, вызываемый launcher-ом.
- SDL UIKit backend в репозитории содержит UIKit app delegate, window и Vulkan surface path.
- ios/main.m использует SDL_UIKitRunApp(argc, argv, ios_launcher_main).
- ios/Info.plist сейчас содержит UIApplicationSceneManifest с OblivionSceneDelegate, в то время как main.m запускает SDL UIKit lifecycle и также содержит собственный диагностический UIWindow/OblivionSceneDelegate. Это потенциальная зона конфликта lifecycle/окон и должна быть исследована. Не объявлять её доказанной причиной до проверки.
- Актуальный recovery patch создаёт Documents/Oblivion/Save и Documents/Oblivion/Logs до запуска SDL; startup log находится в Documents/Oblivion/Logs/oblivion-startup.log.
- Runtime stderr направляется в Documents/oblivion-runtime.log; в более ранних логах использовался Documents/Oblivion/Save/log.txt. Не путать эти разные диагностические файлы/версии.
- Актуальный recovery build всегда показывает folder picker (не пропускает UI по сохранённому LBImportedOblivionPath), импортирует/валидирует Oblivion.exe и Data/Oblivion.esm, готовит Documents/Oblivion/Save и только затем вызывает lb_runtime_main.
- Путь импорта и сохранения должен оставаться внутри sandbox приложения; доступ к внешней папке требует security-scoped access и корректного копирования.

## 6. Последние известные runtime-симптомы (история, не утверждать как текущий тест)

В более раннем запуске на устройстве runtime логировал:
- открытие Documents/Oblivion/Save/log.txt;
- RUNTIME: ENTER argc=3;
- загрузку d3dx9_27.dll, binkw32.dll, Oblivion.exe;
- успешные DLLMAIN, VirtualAlloc, BSA и DirectInput;
- Direct3DCreate9(32);
- обнаружение Apple A18 GPU через MoltenVK и создание Vulkan instance;
- после display fallback корректный режим 393x852, 60 Hz;
- затем SIGBUS (signal 10), stack:
  f_498340 + 2888
  f_4052F0 + 156
  f_40DF80 + 9932
  f_98769C + 3160

Это означает, что в ТОМ запуске игра дошла до D3D9/Vulkan и упала позднее. Это не доказывает, что текущая сборка доходит до той же точки.

Позже пользователь сообщил, что новая диагностическая сборка не создаёт Documents и не оставляет логов. Поэтому сейчас приоритет — подтвердить app entry, sandbox и startup logging, а не продолжать менять DXVK.

## 7. Диагностика отсутствия Documents: правильный порядок

Не угадывать причину. Проверить:
1. Какой именно IPA/app установлен и запущен: bundle ID, version/build, executable, дата/хэш артефакта.
2. Соответствует ли IPA последнему CI run/commit и не устанавливается ли старый файл.
3. Достигается ли main() и вызывается ли LBSetStage("UIApplicationMain STARTING").
4. Создаётся ли Documents и oblivion-startup.log самым ранним кодом.
5. Есть ли crash report до/во время UIApplicationMain.
6. Соответствуют ли Info.plist, scene manifest, SDLUIKitDelegate и используемый SDL entry point друг другу.
7. Проверить sandbox container и доступность Documents средствами устройства/логов.

Если oblivion-startup.log отсутствует, не делать вывод «сломался DXVK»: runtime/DXVK ещё может вообще не запускаться. Если startup log есть, но runtime log отсутствует, локализовать переход от picker/import к runtime. Если runtime log заканчивается на Vulkan/DXVK, работать с графическим стеком.

## 8. Сборка и CI: текущие ограничения

codemagic.yaml и .github/workflows/ios-launcher.yml используют macOS/Xcode runners. В актуальном локальном codemagic.yaml добавлена упаковка ARM64 device .app в unsigned IPA с проверкой Info.plist, архитектуры и отсутствия embedded.mobileprovision; это ещё требует успешного облачного запуска. GitHub Actions workflow пока публикует .app/диагностику, а не IPA. Ни один pipeline не должен включать чужую подпись.

На подключённой Windows-машине ранее не было Xcode/Apple SDK и CMake в PATH. Ранее проводились Apple-target clang -fsyntax-only проверки с SDK из D:\NXNativeWindows\sdk\iPhoneOS.sdk, но syntax-only не является полноценной сборкой, линковкой или запуском. Перед каждым выводом о доступности toolchain проверять текущее окружение заново.

Требуемый результат pipeline:
- iOS device ARM64 build, не только Simulator.
- Явно документированный способ получить артефакт для пользовательской подписи.
- Не использовать автоматическую подпись чужой Team ID.
- Если делается IPA: проверить ZIP integrity, Payload/*.app, Info.plist, executable/архитектуру, bundle ID и отсутствие чужого embedded.mobileprovision/подписи.
- Если CI выдаёт только .app, честно назвать его .app, а не IPA.
- После упаковки проверить, что артефакт действительно содержит свежие бинарники из ожидаемого commit.

## 9. Приоритетный план следующего агента

### Этап A — восстановить достоверность запуска
1. Снять git status, git diff --stat, полный diff критичных файлов, git log, список backup-файлов.
2. Сравнить ios/main.m, ios/Info.plist, SDL UIKit delegate/window с резервными копиями и последним известным состоянием, когда Documents создавались.
3. Разобраться с UIApplicationSceneManifest и SDL UIKit lifecycle. Не создавать конкурирующие UIWindow/scene delegate без доказанной необходимости.
4. Убедиться, что самый ранний startup log создаётся до SDL app launch и его результат/ошибка надёжно фиксируются.
5. Проверить plist валидатором и проверить, что CI app bundle содержит ожидаемые значения.
6. Сделать минимальный device build и package validation. Только после этого просить пользователя установить тестовую сборку.

### Этап B — импорт/файловая интеграция
1. Проверить folder picker, security-scoped URL, start/stop access.
2. Проверить безопасное копирование, проверку Oblivion.exe и Data/Oblivion.esm, повторный импорт и rollback.
3. Проверить Documents/Oblivion/Game и Documents/Oblivion/Save.
4. Сохранить работающий сценарий импорта и логирования.

### Этап C — DXVK/MoltenVK
1. Возвращаться к графике только после доказанного стабильного старта runtime.
2. Использовать точный последний лог и stack trace.
3. Изолировать конкретный вызов/функцию, воспроизводить с минимальным изменением.
4. Проверять Vulkan portability subset, surface/swapchain, formats (BC1/2/3), vertex stride, device features.
5. Не маскировать падения fallback-ами без доказательства причины.

### Этап D — итоговый артефакт
1. Device ARM64 build.
2. Проверка IPA/app bundle и соответствия commit.
3. Артефакт без чужой подписи для последующей самостоятельной подписи пользователем.
4. Инструкция только по необходимому действию пользователя, без повторных общих вопросов.
5. Отдельно перечислить проверенное, непроверенное и оставшиеся риски.

## 10. Обязательный формат отчёта агенту

Каждый рабочий проход должен сообщать:
- Какие файлы реально прочитаны/изменены.
- Какой конкретный симптом/строка лога подтверждает проблему.
- Какова причина (доказана или пока гипотеза).
- Какой минимальный patch внесён и почему.
- Какие проверки реально запущены и их результат.
- Какой commit/артефакт собран.
- Подписан ли он (ожидаемый режим — не чужой подписью; пользователь подписывает сам).
- Что ещё не проверено на реальном iPhone.

Не просить пользователя повторять правила установки/подписи или пересказывать историю проекта. Не начинать новую серию случайных изменений. Сначала прочитать этот файл, PORT_IOS_INVESTIGATION.md, текущий diff и логи.

---
Последнее обновление документа: 2026-11-24.

## 11. Storage recovery and unsigned IPA pipeline update (2026-11-24)

Изменения текущего рабочего прохода:
- ios/main.m: LBEnsureAppDirectories() вызывается до SDL_UIKitRunApp; создаёт Documents, Documents/Oblivion, Documents/Oblivion/Save и Documents/Oblivion/Logs.
- Startup log теперь находится в Documents/Oblivion/Logs/oblivion-startup.log.
- Runtime preamble log находится в Documents/Oblivion/Logs/oblivion-runtime.log; runtime/main.c по-прежнему перенаправляет подробный runtime stderr в Documents/Oblivion/Save/log.txt. IOSBridge.mm picker logging пишет в тот же Documents/Oblivion/Logs/oblivion-startup.log.
- В recovery build folder picker вызывается при каждом запуске; сохранённый LBImportedOblivionPath больше не пропускает UI автоматически.
- ios/Info.plist: UIFileSharingEnabled=true и LSSupportsOpeningDocumentsInPlace=true, чтобы содержимое Documents отображалось в Files; версия 0.6, build 6.
- codemagic.yaml: отключён fallback CI stubs; добавлен шаг упаковки и проверки OblivionLauncher-unsigned.ipa для ARM64 без чужой подписи/provisioning profile.
- .gitignore: локальный tools/impactor/ не попадает в Git.
- PlumeImpactor/Impactor portable 2.7.3 для Windows x64 скачан в tools/impactor/Impactor-windows-x86_64-portable.exe; SHA-256 проверен: ebf939f8c8e74b4cd693d2f9871db4b8304f12396181fdd17404a127427b9923.

Проверки, реально выполненные:
- ios/main.m прошёл clang -fsyntax-only с arm64 iOS target и SDK D:\NXNativeWindows\sdk\iPhoneOS.sdk.
- ios/IOSBridge.mm прошёл такую же Objective-C++ syntax-only проверку.
- ios/Info.plist успешно разобран Python plistlib; обе file-sharing keys подтверждены как Boolean true.
- SHA-256 Impactor совпал с опубликованным хэшем release v2.7.3.

Пока НЕ выполнено:
- Полная компиляция/линковка device .app на macOS runner.
- Упаковка фактической свежей IPA и проверка её артефакта из Codemagic.
- Подписание IPA Apple ID пользователя и установка на iPhone.
- Проверка отображения On My iPhone/Oblivion и создания логов на устройстве.

Не объявлять эту правку установленной или проверенной на iPhone до успешного cloud build и device launch.

## 12. AUTHORITATIVE CURRENT STATUS — 2026-11-24 (supersedes conflicting older notes above)

### Current machine and source of truth
- Working copy: `C:\Users\danil\Downloads\Oblivion_Android_iOS` on the user's connected Windows PC. Work on this local checkout; do not move the project to a cloud/virtual build server.
- Branch: `ios-moltenvk-experiment`; HEAD at last inspection: `a490467 Add Windows iOS build pipeline and crash diagnostics`.
- Working tree is NOT clean: `ios/Info.plist` is modified; multiple `.bak*` and `.diagbak` files are untracked. Preserve them. Do not reset/clean or assume HEAD contains the current Info.plist.
- The older state snapshot in section 4 (HEAD a8203b7) is historical and obsolete. This section wins where older paragraphs conflict.

### Latest real iPhone run: confirmed facts
The user supplied the complete fresh `Documents/Oblivion/Save/log.txt` from the app installed after the local build on 2026-11-24. This is newer than stale files under `logs/device/iphone-current-20261124` (timestamps 10:50–10:51); those are NOT the latest run.
- Runtime log opened; `RUNTIME: ENTER argc=3`.
- 4 GiB guest address range reserved with `mmap(PRIVATE|ANON|NORESERVE)` at `0x7000000000`; null guard `mprotect` returned 0.
- Game folder probes succeeded; `Oblivion.esm`, Meshes BSA and other BSA archives opened.
- `d3dx9_27.dll`, `binkw32.dll`, `Oblivion.exe` loaded; DLL entry calls succeeded.
- CPU/thread/profiler setup, SDL window, DirectInput, Direct3DCreate9, MoltenVK/Vulkan instance/device enumeration and Apple A18 GPU discovery were reached.
- Runtime reached `RUNTIME: GAME ENTRY CALL`, then crashed.
- Diagnostic: `signal=10 code=1 fault_address=0x7000000000`; backtrace: `f_498340 + 2888`, `f_4052F0 + 156`, `f_40DF80 + 9932`, `f_98769C + 3160`, `rt_call`, `lb_runtime_main`, `ios_launcher_main`.

**Proven:** SIGBUS at the address equal to the base of the 4 GiB guest mmap; crash occurs after game entry and observed Vulkan initialization.
**Not proven:** MAP_NORESERVE itself is defective, or which guest instruction/source operation caused the fault. Address coincidence is a lead, not a diagnosis.
Next: resolve `f_498340 + 2888` against symbols/disassembly from the exact matching ARM64 build; inspect guest-memory translation/access and mmap/page commitment/protection. Do not patch mmap speculatively.
No new IPA is currently needed for source inspection. Do not ask the user to reinstall just to repeat the same run.
A failed lookup of `C:\Users\Player\Documents\Oblivion\Plugins.txt` appears separately; do not assume it caused SIGBUS.

### How to build on the actual Windows PC
Read `IOS_WINDOWS_BUILD.md`. From the repository root in PowerShell:
```powershell
.\tools\build-ios-windows.ps1
```
Uses local CMake + Ninja, LLVM clang/clang++ and ld64.lld, extracted iPhoneOS SDK, ARM64 target `arm64-apple-ios27.0`, and local prebuilt MoltenVK archive. Builds:
- `build\ios-windows\OblivionLauncher.app`
- `build\ios\OblivionLauncher-windows-unsigned.ipa`
Options: `-ConfigureOnly`, `-NoPackage`, `-BuildDir <path>`, `-Jobs <n>`. Overrides: `NXW_IOS_SDK`, `NXW_LLVM_BIN`. Keep build directory for incremental builds.
Last recorded package: 2026-11-24 11:07:49, 78,914,721 bytes; bundle `com.oblivion.port`, version 0.6/build 6, ARM64, minimum iOS 27.0. Unsigned by design. User signs/installs locally with their own Impactor/sideload tool. Never use an agent's Apple ID, Team, certificate or provisioning profile. Do not use cloud/virtual servers as the default build/signing route. Unsigned IPA is not directly installable.

### Getting fresh diagnostics from iPhone
- Pair/unlock/trust the iPhone over USB. Portable binaries live in `tools\libimobiledevice\` (ignored by Git; do not install system-wide).
- Start capture: `powershell -ExecutionPolicy Bypass -File .\tools\collect-iphone-logs.ps1`
- Short full-device capture: `powershell -ExecutionPolicy Bypass -File .\tools\collect-iphone-logs.ps1 -AllProcesses -DurationMinutes 2`
- Each run creates `logs\iphone-session-<timestamp>\` containing `device-syslog.log`, `session-info.txt` and copied OblivionLauncher crash reports. Crash reports are copied non-destructively and recopied on exit. Ctrl+C stops unlimited capture.
- IMPORTANT: this collector captures syslog and crash reports; it does NOT export the app's private Documents file `Oblivion/Save/log.txt`. Do not claim otherwise. That file was supplied by the user for the latest repro. To retrieve it, use Files/iTunes File Sharing or a verified AFC Documents-container workflow, and verify timestamps.
- `logs\` is gitignored because it may contain private device data. Never commit/share the whole folder; use only timestamp-verified relevant excerpts with identifiers redacted.

### Mandatory change-documentation rule
Every source/config/build-script change must be documented in the same work pass:
1. Update this handoff with date/time, exact files changed, symptom/evidence, proven cause vs hypothesis, patch intent, commands/checks and outcomes.
2. Update the focused document: `PORT_IOS_INVESTIGATION.md` for technical findings; `IOS_WINDOWS_BUILD.md` for build/pipeline changes; `tools/README-iphone-logging.md` for collection changes.
3. Preserve history; append dated entries rather than silently rewriting historical facts.
4. Mark unvalidated changes UNVERIFIED and name the next required test.
5. Never finish a coding step with undocumented edits. Do not rebuild/install unless required and document why.

Agent startup order: read this file, `PORT_IOS_INVESTIGATION.md`, `IOS_WINDOWS_BUILD.md`, `tools/README-iphone-logging.md`; inspect `git status --short` and current diffs before editing.


## 12. Targeted guest-pointer crash investigation (2026-11-24)

The latest user-provided runtime log proves the app reaches GAME ENTRY CALL and then receives SIGBUS at host fault address MEM (base of the 4 GiB guest mapping). Do not treat this alone as evidence that mmap or MAP_NORESERVE is broken.

Static inspection of generated code found:
- f_498340 calls generated function f_71B290 at guest return address 0x49864C.
- f_71B290 contains a guest object/vtable chain: eax = TL32(esi); edx = TL32(eax);. A zero first dword would make the second guest read target guest address zero, which maps to host address MEM and is blocked by the 64 KiB null guard. This is a plausible explanation, not yet proven as the exact faulting instruction.
- The GUEST CPU register snapshot in the crash handler can be stale: generated functions keep guest registers in C locals and only call SPILL() at call boundaries. The reported ESI=0x00010010 must not be treated as fault-time ESI until the new targeted log confirms it.
- The HOST BACKTRACE f_498340 + 2888 entry is a caller return address after a call, not necessarily the faulting instruction. Use the saved ARM64 HOST ARM64 pc and the exact linked binary/object mapping for symbolication.

Temporary diagnostic-only edits are currently in generated local files gen/exe_35.c and gen/exe_32.c:
- f_769BE0 logs a low-address object immediately after writing its vtable.
- f_76BD40 logs the same object's vtable after f_76A1C0 returns.
- f_71B290 logs ESI and the first object dword before the second dereference, then calls SPILL() so the crash handler captures current guest registers.
- Backups: gen/exe_35.c.bak-before-null-deref-diag-20261124 and gen/exe_32.c.bak-before-null-deref-diag-20261124.

These edits are diagnostic only; no functional fix has been made yet. Do not regenerate gen/ or restore these backups before collecting the next log. Build locally with .\tools\build-ios-windows.ps1 from this Windows checkout. Only ask for a new device run after the diagnostic IPA builds and is validated. Preserve the user's local signing flow; do not use cloud/virtual builds or third-party signing.


## 13. Diagnostic IPA build result (2026-11-24)

The temporary instrumentation compiled successfully after adding stdio.h to the two generated translation units (the first compile attempt correctly failed because stderr was undeclared; this was fixed before the successful build).

Local build command:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\build-ios-windows.ps1 -Jobs 8

Output IPA:
build/ios/OblivionLauncher-windows-unsigned.ipa
Size: 78,914,721 bytes
SHA-256: c5da171e24451f9f0f416ffd94f999435fccb4ff244b9624468c8358c9bbeefb
Mach-O: ARM64 iOS, minimum iOS 27.0, bundle com.oblivion.port, version 0.6 (6)
Archive integrity: ZIP_TEST OK
Executable contains 3 IOS_DIAG marker strings.

The IPA is unsigned by design. It has not been installed on the iPhone. User must sign locally using the established Impactor workflow. This is a diagnostic build, not a confirmed crash fix. After install and reproduction, collect the newly updated Documents/Oblivion/Save/log.txt and filter for IOS_DIAG, then preserve the complete crash block.


## 14. Follow-up device log and unconditional call-path diagnostics (2026-11-24)

User installed the prior diagnostic IPA and supplied a fresh log from app container 75F72699-FAEB-4078-B983-CBECE419357B, timestamped 11:45:09. The crash is unchanged: SIGBUS (signal 10, code 1), fault address 0x7000000000, after RUNTIME: GAME ENTRY CALL. Vulkan/MoltenVK and game file probes still initialize successfully.

Important correction from source audit:
- ios/main.m initially redirects stderr to oblivion-runtime.log, but runtime/main.c then calls freopen(<save_dir>/log.txt, "w", stderr) before runtime initialization. Therefore generated-code fprintf(stderr, ...) diagnostics should appear in the user-provided Save/log.txt; the missing IOS_DIAG records are not explained by a separate stderr file.
- The first f_71B290 diagnostic was conditional (esi < 0x01000000 || !eax). Since no IOS_DIAG appeared, it did not prove the function was never called; the condition may simply have been false, or the crash may occur before the instrumented block.
- f_498340 calls f_71B290 at guest return address 0x49864C (gen/exe_06.c around line 6215). The caller return address in the host backtrace is consistent with this call site but does not by itself identify the exact faulting instruction.

New temporary diagnostics are now unconditional:
- gen/exe_06.c: log caller registers/stack immediately before f_71B290 and immediately after it returns.
- gen/exe_32.c: log all guest registers at f_71B290 entry and log ESI/first dword immediately after the first guest read, before the second dereference.
- Existing f_769BE0 and f_76BD40 object/vtable diagnostics remain.
- Additional backups: gen/exe_06.c.bak-before-unconditional-diag-20261124 and gen/exe_32.c.bak-before-unconditional-diag-20261124. Earlier pre-instrumentation backups remain too.

A fresh local Windows build completed successfully:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\build-ios-windows.ps1 -Jobs 8
IPA: build/ios/OblivionLauncher-windows-unsigned.ipa
Size: 78,914,721 bytes
SHA-256: 2af099ca43f8e04c910ae1544e7966f09663dc5a6698912c99c11263adc3d4a7
Mach-O: ARM64 iOS 27.0, bundle com.oblivion.port, version 0.6 (6). Signing intentionally omitted; user signs locally through Impactor.

This is still a diagnostic IPA, not a functional crash fix. Next device run should answer:
1. Is IOS_DIAG CALLER before f_71B290 present?
2. Is IOS_DIAG ENTER f_71B290 present?
3. What are ESI and the first dword at IOS_DIAG DEREF?
4. Is the after-call marker present?
Do not change mmap size, MAP_NORESERVE, null guard, or game object logic until these results identify the faulting path.


## Exact SIGBUS instruction and B42154 initialization tracing — 2026-11-24

The latest device log (container A4729461-452C-464A-8E44-51DFBB71FA3A, 11:53:24) contains all four unconditional markers:
- CALLER before f_71B290
- ENTER f_71B290
- DEREF f_71B290 (first=00a7f50c)
- CALLER after f_71B290

Therefore f_71B290 completes and returns. The crash is later in f_498340.

The exact matching local ARM64 executable was symbolicated/disassembled:
- Local Mach-O symbol: _f_498340 = 0x10351a214.
- Crash context: ARM64 PC=0x1036731f0, LR=0x103672f88.
- The LR matches the return address after the caller-side fprintf in this function with ASLR slide 0x1580000. The interrupted PC therefore maps to link-time 0x10351b1f0, f_498340 + 0xfdc.
- Instruction at 0x10351b1f0: `ldr w9, [x12, x13]`.
- Crash register dump has x12=0x0000007000000000 and x13=0. This is a guest read at guest address zero, translated to the base of the guest 4 GiB mapping, where the null guard causes SIGBUS.

The matching generated guest code is in gen/exe_06.c, label L_49871B (around line 6315):
```c
eax = TL32(0xB42154u);
ecx = TL32(eax);
edx = TL32(ecx + 0x28u);
```
The first read obtains global pointer B42154; it is zero. The next TL32(eax) dereferences guest address 0. This is now an exact null guest-pointer diagnosis, not an mmap-allocation diagnosis and not a failure inside f_71B290.

Initialization path audit:
- f_498340 calls f_76BD40 at guest return address 0x49851E, before the later failing code.
- f_76BD40 calls f_761DF0.
- f_761DF0 is the only direct writer/initializer found for global B42154 in generated code; it may install the result of an indirect initialization call or take its failure/cleanup path.
- gen/exe_36.c also clears B42154 in cleanup path f_7645C0.
- Static evidence does not yet explain why B42154 remains zero at the later use. Do not patch around the null dereference or change mmap/guard behavior until the initialization trace identifies the failure.

New diagnostic-only instrumentation:
- gen/exe_06.c logs B42154/B42150/B42158 immediately before and after f_76BD40 and immediately before the failing dereference.
- gen/exe_35.c logs f_761DF0 entry, successful global install, normal/failure exit, and f_76BD40 entry/return.
- Backups: gen/exe_06.c.bak-before-B42154-init-diag-20261124 and gen/exe_35.c.bak-before-B42154-init-diag-20261124.
- No functional fix is claimed.

New local unsigned IPA:
- build/ios/OblivionLauncher-windows-unsigned.ipa
- SHA-256: af722d7c94057b9bf6a4d3f7914d7364953838b88cfb6de5291d1638161722cd
- Size: 78,914,721 bytes
- ZIP integrity: OK
- ARM64 iOS 27.0, bundle com.oblivion.port, version 0.6 (6), unsigned for local Impactor signing.
- Packaged executable contains 15 IOS_DIAG markers.

Next device test: install this IPA via Impactor, reproduce once, and provide the fresh Documents/Oblivion/Save/log.txt. Read the f_761DF0/f_76BD40/B42154 markers first. Do not regenerate gen/ or restore the backups before that log is collected.


## Android/iOS runtime parity audit — 2026-11-24

Начат системный аудит против Android target из этого же проекта. Android `android/app/jni/game/CMakeLists.txt` и iOS `ios/RuntimeCore.cmake` компилируют одинаковые `gen/*.c` и `runtime/*`. Подтверждена важная compile difference: Android generated code `-O2`, iOS `-O1`. Это кандидат на parity test, не доказанная причина.

Установлено, что отсутствие маркеров `f_76BD40` не означает сбой dispatch: в `f_498340` после `f_4980D0` нулевой return явно переводит управление на `L_498566`, обходя вызов `f_76BD40` на `0x49851E`; затем код доходит до `f_71B290` и чтения `B42154`. Initializer `B42154` — `f_761DF0`, вызываемый через `f_76BD40`; cleanup очищает указатель в `L_7645C0`.

Подробности, platform differences и следующий план: `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`. Пока не установлено, почему `B42154` остаётся нулём; исходники runtime/gen не менялись, новый IPA не собирался.

Уточнение: локальный Android target — доступная reference-реализация, но ревизия установленного APK ttom795 ещё не подтверждена как идентичная текущему репозиторию. Android использует `<game>/port/save`, iOS — sandbox `Documents/Oblivion/Save`; различие конфигурационного состояния учитывать при сравнении. См. `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`.


## Corrected Android reference: upstream ttom795/Oblivion_Android 0.2.2

Использовать именно внешний upstream https://github.com/ttom795/Oblivion_Android (release tag 0.2.2), а не локальный Android target как эталон. Пользователь подтвердил, что Android и iOS используют те же `Oblivion.exe` и `Data`.

Проведена SHA-1 сверка: локальные `tools/lift.py`, `tools/discover.py`, `tools/regen_gen.py`, `runtime/lift_prelude.h`, `runtime/heap.c`, `android/app/jni/game/CMakeLists.txt` совпадают с upstream 0.2.2. Все 35 runtime files сверены: отличается 7. Главное — `runtime/dispatch.c` отличается только host thread ID logging; `rt_call` / `rt_call_ic` dispatch algorithm совпадает с upstream. Не продолжать считать dispatcher сломанным без новых доказательств.

Фактическое compile difference: upstream Android генерируемый код `-O2`, локальный iOS `-O1`. В generated source upstream `gen/` не опубликован, поэтому direct generated-C comparison недоступен.

Уточнён путь: `f_4980D0` проверяет `B34FC4`, вызывает `f_763DE0`, затем возвращает состояние `B42160`; false ведёт на ветку, которая обходит `f_76BD40`. Следующий root-cause audit: выяснить, почему `f_763DE0` возвращает ноль на iOS, и откуда должны приходить `B42160/B42158`. См. `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`. Runtime/gen не менялись; IPA не собирался.


## New crash-path finding — 2026-11-24

Recovered existing iPhone `save-log.txt`. It shows `Direct3DCreate9(32)` succeeds far enough for DXVK/MoltenVK to create a Vulkan instance and enumerate Apple A18 GPU; the instance is then destroyed before SIGBUS in `f_498340`. The 256 MiB guest VA reservation at `0x60000000` succeeds.

Static control flow: `f_763DE0` creates the D3D9 interface, then allocates a 0x14-byte game wrapper through `f_401F00 -> f_401AA0(B02020)`. If that allocation returns zero, it calls COM Release, leaves `B42160=0`, and returns false. `f_4980D0` then causes `f_498340` to skip `f_76BD40`; `B42154` is never initialized and later dereferenced. This is now the leading explanation: game allocator failure after successful D3D9 creation, not missing Vulkan/D3D9.

Next inspect the precise failure branch in `f_401AA0`: B02020 pool/free-list vs `f_9816F9` fallback. The 256 MiB VirtualAlloc success does not prove the B02020 pool has free blocks. No source changes/IPA in this pass. Full evidence in `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`. Secondary issue: Windows `%USERPROFILE%\Documents\Oblivion\Plugins.txt` currently resolves beneath `Save\Documents\Oblivion\`; separate from this crash.


## 2026-11-24: allocator return-path audit (f_401260 / f_401AA0 / f_401830)

Further static tracing narrowed the active-pool path:

- The global allocator constructor is `f_9D7E40` in `gen/exe_60.c`. It passes `A2FC24 << 20` as the pool capacity to `f_401260(B02020, capacity)`, then registers `f_A16400` for cleanup.
- `f_401260` stores the requested capacity at `B02020+0x0C`, initializes pool bookkeeping (including used/peak counters and tree/free-list metadata), obtains the backing region through the allocator object's virtual method, and initializes its metadata arrays. The prior device log's successful 256 MiB `VirtualAlloc` is consistent with this constructor's initial backing-region request.
- `f_401AA0` has two distinct paths. If `[allocator+0x0C] == 0` it delegates directly to `f_9816F9`. Otherwise it locks `B32B80`, searches the small-block bins / free-tree, and either splits a free block, allocates from the current bump region, or asks `f_401830` to grow the pool.
- The direct bump-region branch (`L_401CE9`) returns `[allocator+0x18] + [allocator+0x10] + 8` and advances the used counter. It does not itself return null. Therefore, for the 20-byte D3D wrapper request, a null return on an initialized pool points to the grow path, not simply to the 20-byte size calculation.
- `f_401830` calls the pool's virtual grow method (vtable slot `+8`). A zero result with the allocator's zero sentinel takes `L_4018CA` and returns zero; a successful grow returns the new region. This is the only active-pool null-return route identified so far.
- `f_A16400` resets `B02020` to its default allocator vtable during cleanup; it is not part of the startup failure path.

**Current conclusion:** the earlier generic suspicion of a failed 20-byte allocation is now narrowed further: if the pool constructor ran as logged, the failure is most likely that the 256 MiB pool had no room left and its grow callback returned zero, or that the pool's used/backing metadata was already invalid. This is not yet proven because the captured runtime log does not expose `B02020+0x10/+0x18/+0x0C` at the failing call, nor the grow callback's return value. Do not patch allocator behavior or enlarge the pool without those values.

### Next evidence-driven checks

1. Resolve the actual runtime value of `A2FC24` and confirm the 256 MiB log event maps to the `f_401260` constructor, not an unrelated reservation.
2. Trace the vtable target used by `f_401260` for initial backing allocation and by `f_401830` for growth; identify the corresponding guest `VirtualAlloc` wrapper and whether growth is capped by `A2FC24`.
3. Inspect startup allocation volume/order before `f_763DE0` and check whether the pool can plausibly consume its full configured capacity before the D3D wrapper is created.
4. If static analysis cannot establish the failing condition, one targeted instrumentation pass should capture only pool capacity, used offset, backing pointer, free-tree root, grow callback target/result, and allocation size at `f_401AA0` / `f_401830`. Avoid repeated diagnostic IPA builds.

No runtime/gen source changes and no IPA build were made in this pass.


### 2026-11-24: PE data confirms pool capacity and resolves its vtable

The original unpacked executable was inspected directly (analysis/Oblivion_unpacked.exe), mapping PE virtual addresses to .rdata:

- A2FC24 = 256 (decimal), so f_9D7E40 requests exactly 256 MiB for the B02020 pool. This is not an inferred value.
- A2F810 contains the pool vtable: [0]=0x00401540, [1]=0x00401170, [2]=0x00401480, [3]=0x00401720.
- The initial-region method 0x00401170 passes (base=0, size, allocation flag 0x1000, protection 4) to the dynamic A28080 API. This matches the captured 256 MiB VirtualAlloc event, although the exact runtime target behind A28080 should still be confirmed from the import-resolution log.
- The pool growth method 0x00401480 is wrapper f_401480, which forwards the requested size to f_9816F9. That routine calls the allocator function pointer at A28194 and has explicit null-return handling. Therefore, after the initial 256 MiB pool is exhausted, growth depends on this separate guest allocator path; the host gmalloc exhaustion log is not sufficient to rule it out.
- The vtable [3] entry 0x00401720 is a virtual dispatch wrapper for the method at vtable offset +8; the call site in f_401830 uses that same offset for growth. The pointer values above were read from executable data, not guessed from function names.

This establishes a concrete capacity boundary: the pool starts with 256 MiB and its overflow path falls back through A28194 -> f_9816F9. The remaining unknown is whether the failing request occurs because the 256 MiB region is genuinely exhausted, because the growth allocator fails, or because the pool's used/base metadata is corrupt. The existing iPhone log does not record those fields, so the distinction remains open.


### 2026-11-24: allocator fallback imports resolved against the PE import table

The PE import directory confirms the two allocator callbacks:

- A28080 is KERNEL32.dll!VirtualAlloc.
- A28194 is KERNEL32.dll!HeapAlloc.
- A28118/A2811C are KERNEL32.dll!LoadLibraryA/GetProcAddress, used by the D3D9 path.

The local iOS HeapAlloc shim in runtime/kernel32.c routes ordinary/process-heap allocations through gmalloc (or pheap_alloc, which itself calls gmalloc). gmalloc logs "guest heap exhausted" if its fixed guest heap limit is reached. The recovered iPhone log contains no such line. This makes a simple guest-heap exhaustion in the pool-growth callback less likely, but does not eliminate it: the captured log may not include every relevant event, and a bad heap handle/allocator state or a different early-return condition still needs to be checked.

The next useful diagnostic is now very narrow and does not require per-function tracing across the game: capture the B02020 pool fields (capacity +0x0C, used +0x10, backing base +0x18, free-tree root +0x24) immediately before the 20-byte request, plus the result from the vtable +8 HeapAlloc growth callback. This single observation distinguishes pool exhaustion, corrupted pool metadata, and fallback allocation failure. No source behavior was changed and no IPA was built.

## 2026-11-24: single-pass allocator diagnostic IPA

Static control-flow analysis confirms that the B02020 pool is initialized with a 256 MiB capacity (A2FC24=256, shifted by 20), a separate backing base from VirtualAlloc, and a zeroed used-offset field. For a small allocation, f_401AA0 should take its in-pool bump path whenever used + aligned_size + 8 <= capacity. It only reaches the fallback allocator when the pool is uninitialized/exhausted or its free-space metadata directs it to grow. The existing iPhone log does not show the pool fields at the failing D3D9 wrapper allocation, so no allocator behavior change is justified yet.

A single targeted diagnostic build was produced locally. Instrumentation is observational only:

- IOS_POOL_INIT logs B02020 capacity, used offset, backing base, roots and the GlobalMemoryStatus-derived physical-memory value after initialization.
- IOS_POOL_ENTER logs size/flags and pool fields for B02020 allocations up to 32 bytes.
- IOS_POOL_ALLOC logs the result and pool fields after the f_401F00 wrapper allocation.
- IOS_HEAPALLOC logs failed HeapAlloc calls and large allocator-metadata requests, including guest caller return address.

The generated executable includes rt.h so LOG expands to the runtime's normal logging path. runtime/kernel32.c and gen/exe_00.c have timestamped .diagbak-20261124 backups. No allocator semantics, heap sizes, VirtualAlloc ranges, or optimization levels were changed.

### Diagnostic build artifact

- Local Windows output: build/ios/OblivionLauncher-windows-unsigned.ipa
- SHA-256: 264415bbc3ecd7d2a8d02ec083485a2153f86c1677470859fa638c0bb80a9c58
- Size: 78,914,729 bytes
- Bundle/version: com.oblivion.port / 0.6 (6); ARM64 iOS 27.0; unsigned
- Archive integrity: zipfile.testzip() == None; executable contains all four diagnostic marker strings.

This is a diagnostic IPA, not yet a verified working game build. It is the one targeted run needed to distinguish an uninitialized pool, a consumed 256 MiB pool, corrupt free-space metadata, or a HeapAlloc growth failure. Once its device log is available, remove the temporary instrumentation and apply only the evidenced fix before producing the release candidate.


## 2026-11-24: iOS display-orientation correction

The latest iPhone runtime log reported `platform: window 393x852`, while the app's Info.plist allows landscape only. SDL UIKit normalizes the created SDL window to the supported orientation, but `runtime/platform_sdl.c` previously passed the pre-normalization `SDL_GetDesktopDisplayMode` dimensions to `user32_set_screen`. As a result, guest `GetSystemMetrics(SM_CXSCREEN/SM_CYSCREEN)` could report portrait dimensions while D3D mode enumeration used the actual landscape SDL window. This is a concrete host/guest display-size mismatch consistent with the false return from `f_4980D0` and the subsequent uninitialized `B42154` path.

Fix applied: after `SDL_CreateWindow`, query `SDL_GetWindowSize(g_window, &w, &h)`, reject non-positive dimensions, and only then call `user32_set_screen(w, h)`. The platform log now explicitly labels these as actual SDL window dimensions.

Build verification: Windows-hosted iOS ARM64 build succeeded; IPA size 78,914,729 bytes; SHA-256 `d82e0717c7624bba8c0eaa09795f9ad507024638159b38ba4459a80352853aab`; Mach-O ARM64, minimum iOS 27.0, bundle `com.oblivion.port` 0.6 (6). `verify_ipa.py` passed its structural checks and `git diff --check` passed. This is a candidate fix, not yet confirmed on-device; do not describe the game as working until it reaches the menu.


## 2026-11-24: D3D9 desktop-mode / SDL-window mismatch

The previous iPhone log contains an explicit mismatch: DXVK/MoltenVK's native adapter mode reports `393x852` (panel-native portrait dimensions), while the app is configured for landscape and `EnumAdapterModes` is generated from the SDL window dimensions. `f_4980D0` validates the selected game mode against the enumerated mode list; a desktop mode that is not in that list can make the routine return false, after which `f_498340` skips `f_76BD40` and leaves `B42154` null. This explains the failure path better than the earlier allocator hypothesis.

Fix applied in `runtime/d3d9_bridge.cpp`: on iOS, `B_IDirect3D9_GetAdapterDisplayMode` now reports the SDL window dimensions (same source as `mode_count` / `EnumAdapterModes`), instead of forwarding the host adapter's native panel mode. Android/desktop behavior is unchanged. A diagnostic log line `GetAdapterDisplayMode iOS window mode WxH (host mode ignored)` identifies the selected source. The previous `Direct3DCreate9 result` diagnostic remains.

### Build after D3D9 mode consistency fix

- Windows-hosted local build succeeded; exit code 0.
- IPA: `build/ios/OblivionLauncher-windows-unsigned.ipa`
- Size: 78,914,729 bytes.
- SHA-256: `80b0f2d3681bd1b4cdf2346211f8b8985b1687612092dcf9be8d26db180ece3a`
- ARM64 Mach-O, bundle `com.oblivion.port`, version 0.6 (6), minimum iOS 27.0; unsigned for local Impactor signing.
- `verify_ipa.py` passed; `git diff --check` passed.
- This is a candidate fix, not a verified working build. Do not claim the game reaches the menu until confirmed.


## 2026-11-24: iOS orientation correction candidate

Further inspection of the previous iPhone log showed the SDL window was actually created as 393x852 (portrait), despite ios/Info.plist declaring LandscapeLeft and LandscapeRight. DXVK then reported and selected 393x852, so the earlier GetAdapterDisplayMode alignment alone could not provide the landscape game mode. SDL 2.30.9's UIKit implementation explicitly reads SDL_HINT_ORIENTATIONS in UIKit_GetSupportedOrientations().

Change: runtime/platform_sdl.c now sets SDL_HINT_ORIENTATIONS to "LandscapeLeft LandscapeRight" on __IPHONEOS__ before SDL_Init. Android and desktop behavior is unchanged. Backup: runtime/platform_sdl.c.bak-ios-orientation-hint-20261124.

Combined candidate IPA (includes the prior iOS GetAdapterDisplayMode SDL-window fix): build/ios/OblivionLauncher-windows-unsigned.ipa
SHA-256: 80651E9B97FFD72C9F92BF730ABB1B1D8BDD316810FFCAF7D94FC4F340FD24CA
Size: 78,914,729 bytes. Build exit code 0; verify_ipa.py passed; git diff --check passed (only existing LF/CRLF warnings).

Not yet tested on-device. Expected diagnostic after installation: platform: window should be landscape (e.g. 852x393 rather than 393x852), and DXVK display mode should follow that orientation. Do not mark the port working until it reaches the main menu and gameplay is verified.


## 2026-11-24: analysis of newly uploaded iPhone logs (log(2).txt)

New uploaded files: log(2).txt (14,465 lines), oblivion-startup.log, oblivion-runtime.log. The latest runtime log confirms game folder import and validation succeeded (Oblivion.exe and Oblivion.esm present); runtime enters game entry. SDL reports actual window 393x852 (portrait). GetAdapterDisplayMode iOS window mode also reports 393x852, so the previous host-vs-SDL display-mode mismatch is no longer present in this run. The orientation candidate did not result in a landscape SDL window in this capture.

MoltenVK 1.4.3 enumerates Apple A18 GPU and creates VkInstance. Direct3DCreate9 returns a valid host object and guest wrapper. There is no CreateDevice call in the log. Crash diagnostics: f_4980D0 returns eax=00a3df00 (low byte 0); B34FC4=04000578; B42160=04000578; B42158=ff000640; B42150=0000102c; B06C54=0; B06C74=1. Then B42154 is still zero at guest PC 0x49871B; signal 10, fault_address=0x7000000000. Therefore the failure remains in the pre-CreateDevice adapter/mode selection path, not file import, Vulkan instance creation, or Direct3DCreate9 object creation.

Source inspection: f_4980D0 checks the selected index B06C54 against the adapter/list object pointed to by B34FC4, then requires a non-null selected entry before returning true. f_498340 branches around f_76BD40 when this check returns false; f_76BD40 is the path that initializes B42154. The current log does not expose the list count/entry pointer contents, so the exact reason f_4980D0 rejects index 0 is not yet proven. Next diagnostic should capture TL32(TL32(B34FC4)) (list count), TL32(TL32(B34FC4)+8) (entry array pointer), TL16(TL32(B34FC4)+0xE), and the selected entry pointer; also log the host IDirect3D9::GetAdapterCount result. Do not assume the remaining cause is orientation until those values are known.

Important correction: the latest log shows GetAdapterDisplayMode and SDL window dimensions agree at 393x852. The prior explanation that the host portrait mode disagreed with SDL's enumerated modes is no longer sufficient to explain the current crash. Do not apply speculative mode-selection bypasses or initialize B42154 unconditionally.


## 2026-11-24: combined orientation enforcement + D3D9 adapter diagnostics candidate

The previous log's 393x852 window is not just a GetAdapterDisplayMode mismatch: SDL's UIKit path computes an orientation mask by intersecting SDL_HINT_ORIENTATIONS with orientations allowed by the app. If the intersection is empty, SDL falls back to the app mask. SetupWindowData swaps width/height only when the final mask excludes portrait. The prior runtime still reported 393x852, so the landscape hint had not produced a landscape-sized SDL window. The plist contains landscape-only UISupportedInterfaceOrientations, but the actual final UIKit mask was not logged yet.

Changes in this candidate:
- runtime/platform_sdl.c now sets SDL_HINT_ORIENTATIONS with SDL_HINT_OVERRIDE before SDL_Init, so lower-priority defaults/environment hints cannot silently supersede the app's landscape request.
- SDL2 SDL_uikitwindow.m logs the hint, app-valid orientation mask, final orientation mask, and requested window dimensions.
- SDL2 SDL_uikitview.m explicitly calls setNeedsUpdateOfSupportedInterfaceOrientations and UIWindowScene requestGeometryUpdateWithPreferences after attaching the SDL root controller. This addresses the iOS 16+ scene geometry request needed to rotate an already active scene. The source backup is SDL_uikitview.m.bak-ios-geometry-20261124.
- D3D9 iOS-only diagnostics now log GetAdapterCount, GetAdapterIdentifier, GetAdapterModeCount, EnumAdapterModes, GetDeviceCaps, CheckDeviceType, CheckDeviceFormat, and adapter-entry construction results. Android/desktop behavior is unchanged; diagnostic LOG calls are guarded by __IPHONEOS__.
- gen/exe_06.c now logs the B34FC4 object layout: adapter count, array pointer, capacity/size/valid fields, first entry, selected index, and f_4980D0 result.

Reason for expanding D3D diagnostics: f_4980D0 is a multi-stage adapter/capability validation function, not simply a null-adapter check. Earlier static/log evidence proves the adapter/mode enumeration path reached GetAdapterDisplayMode and the 0x468 adapter-entry allocation succeeded, but it does not prove which later capability check rejected the candidate. Do not assume GetAdapterCount is zero or bypass f_4980D0. The new logs will isolate the exact failing HRESULT/field.

Latest combined unsigned IPA:
- Path: build/ios/OblivionLauncher-windows-unsigned.ipa
- Size: 78,915,153 bytes
- SHA-256: 13f95d6e9d8507ec7c36a322b3386b72a2abed95a926f0ac1c4dca71113e4cde
- ARM64, bundle com.oblivion.port, version 0.6 (6), minimum iOS 27.0; unsigned for local Impactor signing.
- build-ios-windows.ps1 exit code 0; verify_ipa.py and git diff --check completed without errors (only existing LF/CRLF warnings).

Not device-verified. This is a combined candidate for the next single install/run, not a confirmed working build. On-device results must confirm landscape window dimensions and identify which D3D9 validation call/field rejects the adapter before any final fix is claimed.


## 2026-11-24 follow-up: log(3).txt and combined candidate

- The new device log confirms the selected game copy is readable: `Data`, `Data/Oblivion.esm` (277,504,985 bytes), and `Data/Oblivion - Meshes.bsa` (671,405,897 bytes) all pass stat/open probes. The repeated folder prompt was intentional in `ios/main.m` ("Always show the picker in this recovery build"), not a file-access failure. Changed launcher startup to reuse `NSUserDefaults["LBImportedOblivionPath"]` when the copied game folder still validates; picker is now first-run/recovery only.
- Orientation interpretation correction: `scene.effectiveGeometry.interfaceOrientation=3` is `LandscapeRight`; `UIWindow.bounds=852x393` is already landscape. The stale value is SDL's logical window size, still logged as `393x852`, which then feeds D3D9's display mode. Added a landscape-only clamp in `SDL_uikitviewcontroller.m` so stale portrait-sized `viewDidLayoutSubviews` events cannot revert SDL to portrait, and a sync event in `SDL_uikitview.m` when UIKit's window bounds are landscape but SDL dimensions are portrait.
- Critical diagnostic correction: `ios/RuntimeCore.cmake` defines `LB_IOS`, not `__IPHONEOS__`, for generated game C files. The prior `#if defined(__IPHONEOS__)` guards in `gen/exe_06.c` and `gen/exe_35.c` suppressed the f_4980D0 and adapter-entry diagnostics. Changed those two guards to `LB_IOS`; next device log should now include both markers and expose the actual adapter-list validation result.
- Crash remains unresolved. The log still ends after `f_71B290` returns, with `B42154=0` at guest PC `0x49871B`; do not bypass this null state or call the build playable.
- Combined candidate rebuilt locally on the user's Windows PC with `tools/build-ios-windows.ps1 -Jobs 8`. Exit code 0; IPA size 78,915,113 bytes; SHA-256 `94bae1834d3bf0ae0da68d0a725ea819a96405d2a1d5d71da83441172fd03a42`. Unsigned, bundle `com.oblivion.port`, version 0.6 (6), ARM64, minimum iOS 27.0. `git diff --check` passed (only existing LF/CRLF warnings). This candidate has not yet been installed or validated on-device.


## 2026-11-24 — iOS fallback for null Direct3D9 object at guest PC 0x49871B

- Root fault site dereferences guest global B42154 as an IDirect3D9 COM object and calls vtable slot +0x28 (CheckDeviceFormat). When B42154 is zero, the guest crashes before the method can return.
- Added iOS-only fallback export d3d9_create_guest_fallback() in runtime/d3d9_bridge.cpp. It ensures D3D9 COM vtables are registered, calls host Direct3DCreate9(D3D_SDK_VERSION) on host affinity, and wraps the returned object using d3d9_wrap(IFACE_IDirect3D9).
- Added a guarded check immediately before the 0x49871B dereference in gen/exe_06.c. If B42154 is null, it requests the fallback and stores the valid guest COM handle in B42154; diagnostic output distinguishes installed vs failed fallback. Non-iOS builds are unchanged.
- This is a real Direct3D9 object fallback, not a fake success response. It is intended to let existing CheckDeviceFormat bridge logic execute normally.
- Local Windows-hosted ARM64 iOS build completed successfully (exit 0). IPA: build/ios/OblivionLauncher-windows-unsigned.ipa; size 78,915,193 bytes; SHA-256 92cd3bf9610d16c8bd7a050badfe8a4a4b4926d7b9ffa22275463441190a473d. ZIP test passed; executable contains fallback symbol and diagnostics. Bundle com.oblivion.port, version 0.6 (6), unsigned; sign locally with Impactor.
- Device validation is still pending. This build is a crash-bypass candidate, not a confirmed playable build. On the next run inspect iOS fallback Direct3DCreate9, B42154 fallback installed or B42154 fallback FAILED, then the subsequent CheckDeviceFormat result and next failure location.


## 2026-11-24 — log(4).txt: move D3D9 fallback before adapter initialization

- The device log confirms the late fallback from the previous build worked technically: host Direct3DCreate9 returned 0x10ed69420 and d3d9_wrap produced guest handle 0x20006710. However, it was installed at guest PC 0x49871B, after f_76BD40 had already attempted to initialize the adapter state. The downstream global B350D8 therefore remained null.
- The new crash is not the old B42154 null dereference. It is a null access in f_497E10: its first operation reads guest memory at ecx+0x880, while ecx was loaded from B350D8 and is zero. This exactly explains fault_address=0x7000000880. The call comes from f_498340 at guest return address 0x498D2A.
- Corrected the recovery point in gen/exe_35.c: attempt a real Direct3DCreate9 fallback inside f_761DF0, immediately after the internal factory result is tested, and also on its common failure path. This occurs before f_76BD40 consumes B42154 and before the game tries to initialize B350D8. The existing late guard in gen/exe_06.c remains as a final safety net. All new logic is LB_IOS-only; no fake success HRESULT is introduced.
- Rebuilt locally on the user's Windows PC with tools/build-ios-windows.ps1 -Jobs 8. Exit code 0; IPA size 78,915,193 bytes; SHA-256 63b17a5d41461996c85b8580907f5c14534f02f94bd33de48a9a77ca9a3ba561. ZIP test passed; executable contains early-fallback, failure-path-fallback, and late-fallback diagnostics. Bundle com.oblivion.port, version 0.6 (6), ARM64, minimum iOS 27.0; unsigned for local Impactor signing.
- Device validation pending. Do not describe as playable until it reaches the main menu and gameplay is verified. Orientation is still not fixed in log(4): UIKit bounds are landscape (852x393), but SDL reports platform window 393x852.


## 2026-11-24 follow-up: log(5), orientation root cause, candidate build

- Reviewed uploaded `log(5).txt` (1,981,523 bytes). It still ends at guest fault `0x7000000880`; register state shows `ecx=0`. The previous late fallback installs `B42154=20006710` at guest PC `49871B`, after the earlier initialization path.
- Important provenance finding: this log does **not** contain `IOS_DIAG f_76BD40 enter`, `IOS_DIAG f_761DF0 enter`, or `IOS_DIAG B42154 before f_76BD40`. All three markers are present in the currently built executable. Therefore log(5) does not demonstrate execution of the candidate binary containing the early fallback; do not use it to conclude that the early fallback failed. Future log validation should check these markers first.
- Static trace: `f_498340` calls `f_76BD40`; `f_76BD40` calls `f_761DF0`, then allocates/initializes the 0xB00 graphics wrapper and calls `f_76A1C0`. The caller stores the returned `esi` into `B350D8`; if the wrapper initialization path returns zero, subsequent `f_497E10` dereferences `B350D8+0x880` and faults at `0x7000000880`. This narrows the next graphics investigation to the result of `f_76A1C0` / wrapper construction, but the candidate's device-side trace is still needed before attributing failure to that stage.
- Orientation root cause found in `runtime/platform_sdl.c`: iOS used `SDL_GetDesktopDisplayMode()` dimensions directly. On the test device the display mode was portrait (393x852), so SDL created its fullscreen window portrait even though UIKit later laid out the view landscape (852x393). The later UIKit rotation did not correct SDL's logical window size.
- Fixed iOS initialization to swap width/height when the desktop mode is portrait, before `SDL_CreateWindow`. Android behavior is unchanged. This directly addresses the observed mismatch at creation time.
- Rebuilt with the local Windows build script. Exit code 0. IPA: `build/ios/OblivionLauncher-windows-unsigned.ipa`; 78,915,193 bytes; SHA-256 `67d35fe20768d929e8253e9a0dcde0133aa1ff813b12cc1f68c8283d479f4609`. ZIP test passed; executable contains the early-fallback and f_76BD40 diagnostic markers. Unsigned, sign locally with Impactor.
- This is a candidate build, not yet device-verified or confirmed playable. Next device log should first show SDL `platform: window 852x393` and the `f_76BD40/f_761DF0` diagnostics; then inspect whether `f_76A1C0` returns success and whether `B350D8` becomes nonzero.


## 2026-11-24 log(6) analysis and instrumented candidate

- log(6) confirms orientation fix: UIKit and SDL both report landscape 852x393; runtime prints `platform: window 852x393 (actual SDL window)`. The portrait mismatch is resolved.
- Crash is unchanged: signal 10, fault address `0x7000000880`; guest registers include `ecx=00000000`; backtrace is `f_498340 +16056` (guest return PC `0x498D2A`). The late Direct3D9 fallback still installs `B42154=20006710` at guest PC `0x49871B`, followed by writing RendererInfo.txt and then the null-base dereference.
- Exact log search across all 14,723 lines finds zero occurrences of `IOS_DIAG f_761DF0`, `IOS_DIAG f_76BD40`, and the before/after-callsite markers. However, source control flow in `f_498340` calls `f_76BD40` at guest PC `0x49851E`; `f_76BD40` unconditionally calls `f_761DF0`. Therefore log(6) cannot be used to infer what those functions returned: the installed executable did not contain/run the current diagnostic instrumentation, despite showing the orientation patch.
- Source trace: `f_76BD40` calls `f_761DF0`; on success allocates a 0xB00 wrapper, calls `f_769BE0`, then `f_76A1C0`; a false check sets `esi=0`, and `f_76BD40` returns zero. Caller then leaves `B350D8` null, leading to later `f_497E10` dereference at base+0x880. This is the immediate failure chain to instrument; do not add a null-pointer bypass.
- Fixed a diagnostic blind spot: previous `f_76BD40 after-check` print was guarded by `esi < 0x01000000`, which suppresses output for normal guest object addresses such as 0x60xxxxxx. It now prints unconditionally and safely reports vtable=0 if object is null. Added `f_76BD40 exit result`.
- Rebuilt locally on the Windows PC, exit code 0 (11.64s). Candidate IPA ZIP test passed. Size 78,915,193 bytes; SHA-256 `cd5014ebc3b2a0da9c25efca4445a1601487a8e5cc36d0ea3a05a018d0752960`. Verified executable contains all markers: `IOS_DIAG f_761DF0 enter`, `IOS_DIAG f_76BD40 enter`, `IOS_DIAG f_76BD40 after-check`, `IOS_DIAG f_76BD40 exit result`, `IOS_DIAG B42154 before/after f_76BD40`, and `platform: window`.
- This build is specifically an instrumented diagnostic candidate, not yet a gameplay fix. Do not call it playable. Its purpose is to make the next run identify whether D3D9 factory acquisition, wrapper creation, or `f_76A1C0` validation fails.


## Latest verified iOS diagnostic artifact — 2026-11-24

Current Windows-built IPA: `build/ios/OblivionLauncher-windows-unsigned.ipa`; SHA-256 `cd5014ebc3b2a0da9c25efca4445a1601487a8e5cc36d0ea3a05a018d0752960`; 78,915,193 bytes. ZIP integrity passed. Extracted executable contains the current `IOS_POOL_INIT/ENTER/ALLOC`, `IOS_HEAPALLOC`, `IOS_DIAG f_761DF0`, and `IOS_DIAG f_76BD40` markers. This is an observational diagnostic build, not a gameplay fix and not device-verified. The previous user log does not contain the allocator markers. Next step: finish static review of the B02020 pool / HeapAlloc fallback, then request one controlled launch of this exact IPA; do not ask for repeated reinstalls or generic logs. Keep Android unchanged.


## 2026-11-24 — native iOS runtime branch and Metal probe

Active branch: `ios-native-runtime`. Created `ios/native/LBMetalProbe.h/.mm`, added it to the iOS launcher target, and call it from `ios_launcher_main` before game-folder selection. It directly exercises Metal device/queue/texture/render-pass/command-buffer creation without SDL/Vulkan/DXVK, and logs `NATIVE METAL PROBE PASS/FAIL`. Windows-hosted iOS ARM64 build succeeded. Current unsigned IPA SHA-256: `68acc7c4755ab6038a624f6b243cbe0fbe844f4a57163fb69baf9300cfcf0850`. This is only a native Metal smoke-test milestone; it is not a native D3D9 renderer or playable build. Current iOS path still links DXVK+MoltenVK. Inventory: 16 guest D3D9 COM interface IDs, 248 generated guest-call wrappers, 38 distinct SDL API symbols in shared runtime. Android sources remain unchanged. Next: verify the Metal probe on device, then instrument Android D3D9 method usage to scope the native Metal backend.

## 2026-11-26 — current Windows/iPhone diagnostic state

- User requested no further remote UI interaction, installation, or launch. Do not install or launch the app on the user's behalf; the user will handle installation/launch manually.
- Current local IPA: build/ios/OblivionLauncher-windows-unsigned.ipa; SHA-256 68acc7c4755ab6038a624f6b243cbe0fbe844f4a57163fb69baf9300cfcf0850; size 78,915,761 bytes. ZIP integrity passed. Info.plist: bundle com.oblivion.port, version 0.6 build 6, minimum iOS 27.0, ARM64.
- Verified executable strings include IOS_POOL_INIT, IOS_POOL_ENTER, IOS_POOL_ALLOC, IOS_HEAPALLOC, IOS_DIAG f_761DF0, IOS_DIAG f_76BD40, and platform: window. This is an observational diagnostic build, not a confirmed gameplay fix. Native Metal probe work is present in source/plan, but the current renderer is still DXVK + MoltenVK; do not call the renderer a completed native Metal backend.
- Plum Impactor CLI previously reported successful signing and installation (exit code 0), but the attempted idevicedebug launch failed locally before reaching the device because the supplied bundle identifier was rejected by that utility. No successful app launch or runtime reproduction is confirmed from this session. Do not infer a game crash from that failed host-side launch command.
- A filtered log collector is currently running from tools/collect-iphone-logs.ps1 in session logs/iphone-session-20261126-142034. It captures only OblivionLauncher syslog and copies app crash reports before and after capture. Do not start a duplicate collector. It does not retrieve the app-private Documents/Oblivion/Save/log.txt; that file remains a separate source and must be exported/shared by the user if required.
- Historical crash diagnosis: old device logs show the app creates a D3D9 interface and Vulkan instance, but the game-side D3D9 wrapper/allocator path can return null. B350D8 then remains null and a later dereference at B350D8 + 0x880 causes SIGBUS. The B02020 pool allocator is initialized with 256 MiB; the exact failure (pool metadata/free-list state vs growth callback/HeapAlloc path) remains unproven. Current IPA includes targeted pool/HeapAlloc markers to capture those fields on the next run. Orientation was corrected to landscape 852x393 in a previous device log.
- Next test: user manually opens/installs the exact IPA above and launches the app once while the filtered collector is running. After reproduction, inspect fresh IOS_POOL_*, IOS_HEAPALLOC, IOS_DIAG f_761DF0/f_76BD40 lines and newly copied .ips report. Do not change allocator behavior or make another speculative IPA before this evidence is collected.