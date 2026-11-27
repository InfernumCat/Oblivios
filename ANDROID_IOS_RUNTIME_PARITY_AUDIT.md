# Android / iOS runtime parity audit

Дата: 2026-11-24
Проект: `C:\Users\danil\Downloads\Oblivion_Android_iOS`

## Цель и границы

Android target в этом репозитории используется как рабочая контрольная реализация для iOS. Аудит выполняется по локальным исходникам. Никакие удалённые CI, GitHub-сборки и виртуальные машины не использовались. Исходный код игры и runtime на этом этапе не менялся; новый IPA не собирался.

## Подтверждённая общая архитектура

- Android: `android/app/jni/game/CMakeLists.txt` собирает `gen/*.c`, `runtime/*.c` и `runtime/*.cpp`.
- iOS: `ios/RuntimeCore.cmake` собирает те же каталоги `gen/` и `runtime/` в `OblivionRuntimeCore`.
- Следовательно, обе платформы исполняют один и тот же сгенерированный C-код игры. Расхождение нужно искать в compile flags, platform-specific runtime, порядке старта и timing/threading, а не предполагать, что Android использует отдельную реализацию `f_498340`.

## Подтверждённое объяснение отсутствующих маркеров f_76BD40

В `gen/exe_06.c`, функция `f_498340`:

1. В guest PC около `0x4983BD` вызывается `f_4980D0(c)`.
2. Сразу после возврата проверяется результат `eax`.
3. Если результат нулевой, выполняется явный переход `goto L_498566`.
4. Ветка `L_498566` находится после вызова `f_76BD40` на guest PC `0x49851E`; таким образом, эта ветка штатно обходит вызов `f_76BD40`.
5. Далее выполнение может дойти до `f_71B290` на `0x49864C` и до чтения `B42154` на `0x49871B`.

Это объясняет наблюдаемую комбинацию: маркеры `f_76BD40` отсутствуют, маркеры `f_71B290` присутствуют. По имеющимся данным это **не доказывает ошибку rt_call/rt_call_ic и не указывает на вход в середину функции**. Это нормальная ветка control flow. Условие её выбора — результат `f_4980D0`.

## B42154: подтверждённые read/write paths

- Основной initializer: `f_761DF0` в `gen/exe_35.c`. Он выделяет/получает объект через связанные allocator calls и записывает адрес в `B42154` через `TS32`.
- `f_76BD40` в `gen/exe_35.c` вызывает `f_761DF0`; в текущем сгенерированном коде это единственный найденный прямой call site initializer.
- Cleanup: label `L_7645C0` в `gen/exe_36.c` освобождает объект при ненулевом указателе и очищает `B42154`.
- Чтения `B42154` встречаются в `exe_06.c`, `exe_19.c`, `exe_35.c` и `exe_36.c`.
- Последний пользовательский лог фиксирует `B42154=0` непосредственно перед чтением по guest PC `0x49871B`; последующее чтение через нулевой guest address приводит к SIGBUS на iOS null guard.

Открытый вопрос: почему на проблемном запуске ветка после `f_4980D0` обходит initializer, хотя позднее код безусловно использует `B42154`. Нужно установить, должен ли указатель быть уже создан более ранним путём, либо состояние/результат `f_4980D0` отличается от Android.

## Подтверждённые различия Android и iOS

### Compile flags generated game code

Android `android/app/jni/game/CMakeLists.txt`:
- `-O2`
- `-mtune=cortex-a73`
- `-fno-strict-aliasing`
- `-fwrapv`
- `-fsigned-char`

iOS `ios/RuntimeCore.cmake`:
- `-O1`
- `-fno-strict-aliasing`
- `-fwrapv`
- `-fsigned-char`

**Подтверждённое расхождение:** generated game code на Android компилируется с `-O2`, на iOS — с `-O1`. Это системная разница всего массива `gen/*.c`, а не отдельной функции. Она является кандидатом на parity test, но пока не доказана как причина нулевого `B42154`. Не менять уровень оптимизации без отдельной контролируемой проверки.

### Memory ordering

`runtime/lift_prelude.h` включает plain volatile guest loads/stores на AArch64, если не задан `LB_STRICT_ORDER`. Android CMake оставляет `LB_STRICT_ORDER` выключенным по умолчанию; iOS также не определяет этот macro. По текущим настройкам обе платформы используют одинаковый default memory-order mode. Не считать strict-order расхождением без новых данных.

### Runtime/platform differences with possible timing impact

- `runtime/d3d9_bridge.cpp`: если touch backend доступен, Android выставляет `D3DPRESENT_INTERVAL_ONE`, iOS попадает в non-Android ветку `D3DPRESENT_INTERVAL_IMMEDIATE`. Это может менять cadence кадров и timing многопоточного старта.
- `runtime/kernel32.c`: Android дополнительно управляет affinity гостевых потоков (fast cores / optional singlecore mode); iOS использует стандартный scheduler без этого Android-specific механизма.
- `runtime/platform_sdl.c`: Android и iOS оба запрашивают fullscreen SDL window; различия в event/lifecycle остаются предметом отдельного аудита.
- `runtime/touch.cpp`: для `GAME_OBLIVION` виртуальный pad отключён; Android и iOS различаются в доступности touch backend, но это пока не связывает напрямую с `B42154`.
- `runtime/main.c`: обе платформы используют один loader, один `mmap` guest memory и один `rt_call`; `LB_IOS` меняет entry/log/crash-handler path, а Android отдельно обрабатывает storage path и Android UI.

VSync/timing и Android affinity — проверяемые гипотезы, не установленная причина.

## Следующие действия аудита

1. Сопоставить условия/состояние, от которых зависит return value `f_4980D0`, и установить, почему на iOS выбирается ветка `L_498566`.
2. Найти все косвенные call sites/cleanup paths `f_7645C0` и порядок их выполнения относительно первого использования `B42154`.
3. Сопоставить Android/iOS launch sequence и первые frame/present события, включая VSync и создание потоков.
4. Выполнить контролируемую parity-проверку compile flags: в первую очередь сравнить `-O1` и `-O2` на iOS без других одновременных изменений.
5. Не добавлять новые per-function маркеры и не выпускать IPA до появления проверяемого общего объяснения.

## Текущий статус

- Статический аудит начат и зафиксирован.
- Доказано, почему отсутствуют маркеры `f_76BD40`: выполнение обходит вызов по явной ветке из `f_4980D0`.
- Системная причина, по которой `B42154` остаётся нулём, ещё не установлена.
- Исходники игры/runtime не изменялись; IPA не собирался.


## Уточнение контрольной базы

Локальный Android target подтверждён как часть этого репозитория и компилирует общий runtime/gen. Однако точная ревизия установленного пользователем APK от ttom795 пока не подтверждена как совпадающая с текущим локальным Android target. Поэтому выводы выше — сравнение двух target-ов в локальном проекте, а не доказательство идентичности установленного APK и исходников.

Ещё одно подтверждённое различие состояния: Android runtime при запуске с launcher использует `<game>/port/save`, iOS получает отдельный sandbox путь `Documents/Oblivion/Save` через `argv[2]`. Значит, конфиги/сохранения Android и iOS могут быть разными. `oblivion_seed_prefs` создаёт низкие настройки только если INI ещё отсутствует; существующий файл не перезаписывается. Это следует учитывать при сравнении startup state.


## ВАЖНОЕ УТОЧНЕНИЕ: reference — upstream GitHub ttom795, а не локальная Android-папка

Проверка по прямому запросу пользователя: контрольный проект — **https://github.com/ttom795/Oblivion_Android**, release tag **0.2.2** (GitHub latest release), а не Android target внутри текущего локального форка. Текущий upstream main commit на момент проверки: `d15849906bd3389f2356cb37212c9276d0e10f7a`. Файлы, перечисленные ниже, сверены также с tag `0.2.2`; их blob SHA совпадают с main.

Пользователь подтвердил, что Android и iOS используют те же `Oblivion.exe` и `Data`. Поэтому различия игровых данных не рассматриваются как первичная гипотеза.

### Проверка локального форка против upstream 0.2.2

Сравнение выполнено по Git blob SHA-1 для всех 35 файлов каталога `runtime/` и выбранных build/generator файлов.

**Полностью идентичны upstream:**
- `tools/lift.py` — `0a55f71ae8124b5f0024abcc3fe9eac4730a8f41`
- `tools/discover.py` — `cd5ee13c5657a65daf8cdbecc10d8f0c69d38b12`
- `tools/regen_gen.py` — `4a9550807b75acf9121d367adbeee8cc829f4104`
- `runtime/lift_prelude.h` — `6430c92588d1d9dbfa5e176901128a18bd933462`
- `runtime/heap.c` — `def55fe64a8370f5998557c5f6029d93ee1cb999`
- `android/app/jni/game/CMakeLists.txt` — `79786ffe579aeff75bea6334d6a2ee0698f016d6`

Это подтверждает, что генератор и Android build recipe в локальном форке совпадают с официальным ttom795 0.2.2. Папка `gen/` не входит в upstream repository (сгенерированный игровой код не опубликован), поэтому байт-в-байт сравнить `exe_*.c` с upstream нельзя. Диагностические маркеры в локальном `gen/` являются локальными изменениями.

### Отличающиеся runtime-файлы

Из 35 файлов `runtime/` отличия найдены в 7:

- `runtime/main.c`: iOS entry wrapper `lb_runtime_main`, Darwin crash handler и подробные логи; последовательность загрузки DLL/EXE и вызова guest entry в основном сохранена. Из diff не выявлено изменения алгоритма `rt_call` или порядка DLL init.
- `runtime/dispatch.c`: отличие только в получении/формате host thread ID через `rt_host_tid()`. Алгоритмы `lookup_entry`, `rt_call`, `rt_call_ic`, кэш функций и вызов guest-функций совпадают с upstream.
- `runtime/kernel32.c`: iOS-совместимость `st_mtimespec/st_mtim` и условная компиляция Android affinity globals; тела Android affinity остаются под `__ANDROID__`. Это не объясняет наблюдаемое guest-значение.
- `runtime/rt.h`: добавлен helper `rt_host_tid()`.
- `runtime/prof.c`: profiler отключён на iOS, так как upstream sampler использует Linux `/proc` и signal context.
- `runtime/platform_sdl.c`: fullscreen condition локально расширен с Android на iOS.
- `runtime/d3d9_bridge.cpp`: на Apple отключён внешний shell-вызов `import` для debug frame-bisection.

Ни одно из этих отличий пока не доказано как непосредственная причина `B42154=0`. В частности, версия о сломанном iOS dispatch сейчас не поддерживается сравнением: dispatch-алгоритм совпадает с upstream.

### Реальное различие компиляции

Официальный upstream Android CMake и локальный Android CMake идентичны и собирают `gen/*.c` с `-O2`. Локальный iOS `ios/RuntimeCore.cmake` собирает те же generated C-файлы с `-O1`. Это подтверждённое системное различие, требующее контролируемого теста, но пока не установленная причина.

### Уточнение control-flow и следующий объект исследования

`f_4980D0` читает global `B34FC4`. Если он равен нулю, функция вызывает `f_763DE0`, сохраняет её return в `B34FC4` и в итоге возвращает boolean в `AL`. В `f_498340` нулевой результат ведёт на `L_498566`, обходя `f_76BD40`. `f_763DE0` возвращает global `B42160` и внутри проверяет/создаёт связанное состояние через `B42158`, allocator/virtual calls. Значит, следующий статический аудит должен проследить **почему `f_763DE0` возвращает ноль на iOS** и где/когда должны быть инициализированы `B42160` и `B42158`, прежде чем делать вывод о `B42154`.

### Ограничения текущего вывода

- Не подтверждено, какой именно APK/release пользователь установил на Android; upstream release 0.2.2 используется как source baseline.
- Пользователь подтвердил одинаковые игровые файлы, но Android/iOS config/save state может различаться.
- Исходники runtime/gen не менялись, IPA не собирался.
- Временные upstream snapshots хранятся только в локальной папке `.audit_upstream/` для сравнения; это не source changes.


### Дополнительная трассировка upstream-паритета: B42160 / B42158

В локальном generated code найден более ранний gate:
- `f_4980D0` читает `B34FC4`; если 0, вызывает `f_763DE0` и сохраняет return обратно в `B34FC4`.
- `f_763DE0` проверяет `B42160`. Если указатель ещё нулевой, использует `B42158` и indirect calls через guest function pointers `A28118/A2811C`, затем создаёт объект через последующие calls. В конце возвращает `B42160`.
- Если `B42160` остаётся нулём, `f_4980D0` возвращает false; `f_498340` закономерно переходит на `L_498566` и пропускает `f_76BD40`.
- Все найденные записи `B42160` находятся в `f_763DE0` (инициализация/сброс) и cleanup `exe_36.c`; `B42158` создаётся в `f_763DE0` и очищается cleanup. Значит, непосредственный следующий анализ — точная причина failure внутри цепочки создания объекта `B42158 -> B42160`, включая target addresses `A28118/A2811C` и allocator helpers.

Это пока статический вывод по сгенерированному коду. Android log с тем же запуском позволил бы сравнить значения `B42158/B42160/B34FC4`, но новый iOS diagnostic build сейчас не нужен.


## 2026-11-24: Crash narrowed to game-heap allocation after D3D9 succeeds

Recovered and inspected the existing iPhone runtime log:
`logs/device/iphone-current-20261124/save-log.txt` (317 lines; this is a prior captured run, not a newly generated log).

Key observed sequence:
- Guest runtime maps 4 GiB at host base `0x7000000000`; null guard succeeds.
- Both guest DLLs load and their DLLMAIN calls return successfully.
- `Oblivion.exe` loads with entry `0x0098769C`, image size `0x00805000`.
- First large guest heap reservation succeeds: `VirtualAlloc(0, 268435456, 0x1000) = 0x60000000`.
- Additional fixed guest virtual-memory reservations succeed.
- `Direct3DCreate9(32)` is called.
- DXVK 1.9.2 initializes Vulkan on Apple A18; MoltenVK creates a VkInstance, enumerates the physical GPU, and reports available memory.
- The VkPhysicalDevice and VkInstance are then destroyed before the SIGBUS in `f_498340`.
- The log contains no `CreateDevice` call before the crash.

Static code path explains this sequence:
- `f_763DE0` calls the resolved D3D9 factory (the only `Direct3DCreate9(32)` call before `f_498340`), then requests a 0x14-byte game object via `f_401F00`.
- `f_401F00` delegates to `f_401AA0` using global allocator object `B02020`.
- If the 0x14-byte allocation returns zero, `f_763DE0` enters `L_763E59`: it clears `B42160`, calls COM Release on the newly created D3D9 interface, and returns zero.
- `f_4980D0` then returns false; `f_498340` takes its skip branch and never calls `f_76BD40`. Consequently `f_761DF0` never initializes `B42154`, which is later dereferenced at guest PC `0x49871B`.

This is a much tighter explanation than the earlier generic "D3D9/Vulkan startup" hypothesis: **the D3D9/Vulkan object is created, then released because the game's 20-byte wrapper allocation appears to fail**. The allocator failure is strongly indicated by the release/skip sequence, but its exact cause (pool exhausted/corrupted, allocator state, or compiler/runtime interaction) is not yet proven.

### Allocator path details

- `f_401F00` requests 0x14 bytes from `B02020`, with allocation flag 1.
- `f_401AA0` locks the global allocator critical section `B32B80`, then uses the `B02020` pool metadata/free lists; if the pool backing pointer is absent it falls back to `f_9816F9`.
- The 256 MiB `VirtualAlloc` reservation at `0x60000000` succeeded in the captured run, so initial guest VA reservation itself is not the failing call.
- `gmalloc` is mutex-protected and logs explicit guest-heap exhaustion; the captured log has no such message. This does not prove the separate `B02020` pool is healthy or has free blocks.
- Local `runtime/kernel32.c`, `runtime/heap.c`, `runtime/shims.c`, `runtime/d3d9_bridge_gen.cpp` and the D3D9 bridge implementation were compared with upstream tag 0.2.2. The D3D9 shim registration and COM wrapper code match upstream. Local D3D9 bridge difference is only disabling the debug frame-bisection shell command on Apple.
- The iOS/Android optimization difference remains: iOS `-O1`, official Android `-O2`. This is now a relevant controlled parity candidate because the failure is inside generated game allocator code, but not yet a proven cause.

### Secondary issue found in the same log

The game requests `C:\Users\Player\Documents\Oblivion\Plugins.txt`, but the iOS path resolver maps it under `Documents/Oblivion/Save/Documents/Oblivion/Plugins.txt` and reports file-not-found. This is a separate Windows-profile path mapping issue; it does not explain the D3D9 release or the current SIGBUS, and it has not been changed.

### Next investigation

Trace the exact return path of `f_401AA0` for the 0x14-byte request: distinguish B02020 pool allocation failure from fallback allocator failure, then inspect which pool field/free-list is invalid or exhausted. Do not mask the null pointer, enlarge heaps, alter mmap, or change optimization blindly. No runtime/gen source changes and no IPA build were made in this pass.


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


## 2026-11-24: current allocator-diagnostic IPA re-verified

The current file at `build/ios/OblivionLauncher-windows-unsigned.ipa` was independently re-checked on the Windows build PC after the allocator instrumentation was found in the working tree.

- Current SHA-256: `cd5014ebc3b2a0da9c25efca4445a1601487a8e5cc36d0ea3a05a018d0752960`.
- Size: 78,915,193 bytes; executable: 78,913,056 bytes.
- ZIP integrity test: passed (`testzip() == None`).
- The executable contains `IOS_POOL_INIT`, `IOS_POOL_ENTER`, `IOS_POOL_ALLOC`, `IOS_HEAPALLOC`, `IOS_DIAG f_761DF0 enter`, and `IOS_DIAG f_76BD40 enter` markers.
- This supersedes the earlier allocator-diagnostic artifact hash `264415bbc3ecd7d2a8d02ec083485a2153f86c1677470859fa638c0bb80a9c58` recorded above; the current IPA includes the pool instrumentation as well as the earlier Direct3D initialization markers.
- The last supplied `log(7).txt` does not contain the newer allocator markers, so it cannot answer whether B02020 is uninitialized, exhausted, or has invalid metadata. The current IPA is still diagnostic-only and has not been verified on-device.
- No allocator semantics, heap limits, Android sources, or optimization flags were changed in this step. One controlled launch of this exact IPA is needed only after the static checks are complete.


### Diagnostic isolation and rebuild hygiene

Before the next device run, all `IOS_POOL_*` and `IOS_HEAPALLOC` log statements were wrapped in `#if defined(LB_IOS)`. This prevents the shared generated/runtime sources from emitting iOS-only diagnostic output in Android builds. The iOS build was rerun on the Windows PC with `tools/build-ios-windows.ps1 -Jobs 8`; it completed successfully (exit code 0, 30.40 s). The resulting IPA retained SHA-256 `cd5014ebc3b2a0da9c25efca4445a1601487a8e5cc36d0ea3a05a018d0752960`; only the platform guards changed, so the iOS diagnostic payload is unchanged. `git diff --check` passed. No Android build or Android behavior was changed.
