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
