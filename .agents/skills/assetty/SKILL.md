---
name: assetty
description: >
  Optimize glTF/GLB assets with the assetty CLI (one native binary, Zig):
  inspect with `info --json` / `textures [--encode N]`, list `presets`,
  run `optimize` single or batch with built-in presets (mobile/desktop/web),
  custom .zon/.json specs, --strip-animations, --report JSON. Covers all
  9 pipeline steps (prune/dedup/weld/join/textures/quantize/simplify/
  compress/animops), KTX2 format mapping (ETC1S/UASTC payloads transcode to
  ASTC/BC7 at load), EXT_meshopt_compression loader requirement, the
  failed-step-with-exit-0 trap, preset resolution from cwd vs built-ins,
  and the verify-after-optimize loop. Use when asked to optimize, compress,
  shrink or prepare a .glb/.gltf model for web/mobile/desktop/game,
  reduce asset weight/VRAM/draw calls, encode textures to KTX2, batch-
  process a folder of models, or work in the assetty repo.
  Triggers: assetty, "оптимизировать модель", "сжать GLB", "уменьшить вес
  ассета/модели", "подготовить модель для веба", optimize glb, KTX2,
  meshopt, quantize, gltfpack alternative.
---

# assetty CLI — оптимизация glTF/GLB ассетов

Один бинарь (0.3.2): CLI + десктопное приложение. Источник иммутабелен по
дизайну: optimize читает оригинал и пишет новый самодостаточный `.glb`
(все внешние ресурсы инлайнятся, ни одного `uri` не остаётся). Правда — в
самом бинаре: `assetty -h`, `--version` = `assetty 0.3.2` (в
`build.zig.zon` лежит 0.1.0 — не верь ему). Сборка из исходников, если бинаря
нет: `zig build` (фронтенд через bun), `zig build -Dapp=false` — только CLI.

## Железные правила

- **Никогда не вызывай bare `assetty`, `assetty app`/`--app`/`-a`, или
  `assetty <file.glb>`** — это открывает GUI и вешает агента. Только
  подкоманды: `info`, `textures`, `presets`, `optimize`, `help`,
  `--version`/`-V`/`version`. Алиасы help: `-h`, `--help`, `help` (exit 0,
  usage в stdout).
- **Явный `-o` всегда.** Дефолт single-режима — `<stem>.opt.glb` в **cwd**
  (не в папке входа!). Защита «output == input» — сравнение строк, без
  канонизации: `-o ./dir/model.glb` при входе `dir/model.glb` проходит и
  **перезаписывает источник** (проверено). Защита работает только при
  байт-идентичной строке пути. Всегда давай `-o` с путём, заведомо
  отличным от входа, и никогда не `-o` внутрь папки исходников без нужды.
- **Exit 0 ≠ всё сработало.** Упавший шаг (классика — `textures` не
  закодировался): stdout печатает `[textures] FAILED — причина`, на stderr
  уходит `optimize: <file>: step 'textures' failed (…)`, в report шагу
  ставится `"failed": true`, а **exit code остаётся 0** и файл записан,
  но не как просили. Агент обязан парсить report/stdout, а не верить exit
  code. Обратно: `applied:false` без `failed` = просто skipped (например,
  уже KTX2 или 0 картинок) — это не ошибка.
- **Pre-flight:** сначала `info --json`, потом optimize, потом сверка.
  Не optimize вслепую.
- **Не удаляй и не правь исходники.** Все прогоны — в отдельный out/out-dir,
  report рядом. Итерации (512/1024/качество) бесплатны: источник не тронут
  (при правильном `-o`, см. выше).

## Рабочий цикл

```sh
T=$(mktemp -d)   # или осмысленная папка out/ в проекте
assetty info model.glb --json > $T/info.json          # что внутри
assetty textures model.glb --json                     # если тяжёлые текстуры
assetty optimize model.glb --preset mobile \
  -o $T/model.mobile.glb --report $T/model.mobile.json
assetty info $T/model.mobile.glb --json               # сверка
python3 -c "import json;d=json.load(open('$T/model.mobile.json'));print(d['deltas']);print([(s['kind'],s['applied'],s.get('failed',False)) for s in d['steps']])"
```

Критерии приёмки результата (все обязательны перед «готово» пользователю):

1. Report распарсен: ни одного `steps[].failed`; в batch
   `succeeded == count`.
2. `deltas` вменяемы: triangles не изменились без `simplify`; animations→0
   только если strip был осознанным (`--strip-animations` или
   `prune.animations=false`); draw_calls упал только от join — ожидай этого.
3. `extensions_required` результата совместим с загрузчиком целевого
   рантайма (см. meshopt ниже). `assetty info` meshopt-файлы открывает
   (counts only, payload не декодирует) — это **не** доказательство, что
   их откроет твой движок.
4. Source не изменился (при паранойе — md5 до/после). Output существует и
   его размер = `after.disk` из report.
5. Для meshopt/KTX2-результата — открыть в целевом движке/вьювере, если он
   доступен. Без него честно сказать, что проверка ограничена `info`.

## Команды

| Команда | Что делает |
|---|---|
| `assetty info <file.glb\|gltf> [--json]` | counts (сцены/ноды/меши/примитивы/материалы/текстуры/анимации/скины/джойнты), triangles/vertices/draw calls, disk split (json/bin), VRAM est (mips-aware, rgba8), per-image таблица, garbage-списки, `extensions_used/required`. Human или `--json`. |
| `assetty textures <file> [--encode N] [--json]` | per-image факты. `--encode N` — **dry-run**: только цифры в stdout (ничего не пишет, вопреки README; код `cli/src/main.zig:362` runEncode ничего не сохраняет). Хардкод: mode etc1s, quality=128, normal-map по имени содержит `normal`. |
| `assetty update [--check] [--json] [--feed <url\|path>]` | Проверка новых релизов на GitHub. `--check`/`check` — только отчёт (exit 0 и при доступном обновлении). Bare `update` — скачать архив, сверить sha256 из **подписанного** manifest, распаковать в staging-кэш, проверить `--version` staged-бинаря и заменить текущий исполняемый файл. |
| `assetty presets` | имена пресетов: сканирует `presets/` в cwd + dirs рядом с бинарём, сортировка, дедуп; пусто → фолбэк `mobile/desktop/web`. |
| `assetty optimize <in...> [--preset <spec>] [step flags...] [-o out] [--out-dir dir] [--report r.json]` | pipeline → `.glb`. `--preset` **не обязателен**, если заданы step-флаги (см. «Флаги шагов») или одиночный `--target`. Алиасы: `-p`, `--preset=`, `--out=`, `--report=`, `--out-dir=`. Неизвестный `--flag` → exit 2 (раньше молча игнор). |

Exit codes: `0` ok, `2` любая ошибка (нет файла, битый GLB, плохой
пресет…). Сообщения ошибок — в stderr (`std.debug.print`), stdout только
результат. Машиночитаемый канал для optimize — всегда `--report` файл.

`info --json` поля: `file, container, generator, version,
extensions_used[], extensions_required[], counts{scenes,nodes,meshes,
primitives,materials,textures,images,animations,skins,joints},
geometry{triangles,vertices,mesh_instances,draw_calls},
disk{total,json,bin,json_pct}, vram{total_est, images[{index,name,format,
width,height,vram,disk,has_mips}]}, garbage{unused_nodes,
unused_materials, unused_textures, unused_images, no_mips_images,
uncompressed_embedded}`. `garbage.*` — диагноз перед оптимизацией:
`uncompressed_embedded` = PNG/JPEG в GLB просится в KTX2;
`no_mips_images` = нет мипов (добивает VRAM и даёт shimmering);
`unused_*` снесёт prune.

`textures --encode N --json` добавляет `encode_request:N` и
`encode{index,name,mode,quality,srgb,normal_map,width,height,mip_levels,
format,source_bytes,ktx2_bytes,vram_before,vram_after,psnr_db}` или
`"encode": null` (картинка не embedded / не декодируется — причина
напечатана на stdout `encode: [N] skipped: …`, exit всё равно 0).
N вне диапазона → stderr + exit 2. Маленькие картинки KTX2 часто
**больше** PNG на диске (1×1: 69→314 B; 256px: 3.7→5.7 KiB) при выигрыше
VRAM — для диска это регрессия, скипай через overrides.

`update` детали: фид по умолчанию —
`https://github.com/LisovskiyIvan/assetty/releases/latest/download`
(config.repo зашит в бинарь). Manifest верифицируется Ed25519-ключом из
`core/src/update_key.zig` **до** чтения содержимого; нет подписи →
`update: the release manifest is not signed…` exit 2; локальный
`--feed <dir>` без валидной подписи реального ключа тоже откажет (это
фича). `--json`: `{current,latest,available,asset,download_url,notes_url,
mode:check|update,installed}`. Bare update пишет staging в
`$ASSETTY_CACHE_DIR/updates/<version>` или кэш юзера
(`~/.cache/assetty` на Linux), на ошибке текущий бинарь не трогается.
Агенту: **не запускать bare `update` без явной просьбы пользователя** —
он заменяет сам бинарь; для проверки всегда `--check`.

## Флаги шагов (основной интерфейс, gltfpack-style)

Флаги — первичный способ; `.zon`/`.json`-пресет нужен только для texture
rules и много-полевых per-image overrides. Примеры:

```sh
assetty optimize model.glb --textures etc1s --quality 128 --max-size 1024 \
  --quantize --meshopt -o out/model.web.glb --report out/r.json
assetty optimize model.glb --preset mobile --quality 200 --simplify 0.5 \
  --strip-animations -o out/model.glb
```

Семантика (проверено на бинаре 0.3.2+):

- **Flags-only** (нет `--preset`): выполняются **ровно названные шаги**
  (дефолты структур + твои knob'ы, канонический порядок prune→dedup→weld→
  join→textures→animops→quantize→simplify→compress). Report: preset
  `"flags"`, target `desktop`, если не дан `--target`. Одиночный
  `--target web` без шагов = built-in пресет web (со всеми его ловушками
  ниже). Ни шагов, ни пресета, ни target → exit 2.
- **С `--preset`**: флаг патчит поля существующего шага, отсутствующий шаг
  вставляет в каноническую позицию с дефолтами, `--no-<step>` сносит шаг
  из пресета. `--target` переопределяет target пресета.
- **Knob имплицит шаг**: `--quality/--max-size/--rdo/--mips/--no-mips/
  --zstd/--supercompression/--reencode-ktx2/--apply-rules/--skip-texture`
  ⇒ textures; `--position-bits/--uv-bits/--normal-oct/
  --meshopt-compression` ⇒ quantize; `--simplify-error/--aggressive/
  --lock-borders/--weight-normal/--weight-uv` ⇒ simplify;
  `--weld-tolerance` ⇒ weld; `--prune-unused-*/--keep-animations` ⇒ prune;
  `--dedup-*/--no-dedup-*` ⇒ dedup; `--anim-epsilon/
  --remove-constant-tracks/--keep-constant-tracks` ⇒ animops.
- Switch'и: `--prune --dedup --join --quantize --animops --compress`
  (`--meshopt` = alias compress-шага, **не** quantize.meshopt_compression —
  тот включается `--meshopt-compression`, тоже имплицирует quantize);
  `--no-<step>` удаляет. Bool-формы: `--flag`, `--flag=true/false`,
  `--no-flag`, `--no-flag=false`.
- Опциональные значения: `--weld[TOL]`, `--simplify[RATIO]`,
  `--textures[FORMAT]` — значение через `=` всегда; пробелом — только
  если следующее слово bare (без точки/слэша, т.е. не входной файл) /
  число. `--textures bogus` → exit 2 с ожидаемыми форматами; `--textures
  in.glb` формат не съедает. Ratio simplify валидируется (0,1] сразу.
- `--skip-texture <name|#index>` повторяется, добавляет skip-override
  (name = substring как в overrides). `--strip-animations` теперь
  **гарантирует** prune-шаг (раньше на пресете без prune молча no-op).
- Значения: `--knob value` и `--knob=value` эквивалентны; enum'ы
  (`--texture-format`, `--target`, `--supercompression`) регистронезависимы.
  Ошибки: `optimize: --simplify: ratio must be in (0, 1]`, `expected
  auto, astc, bc7, etc1s or uastc`, unknown option — всё exit 2 до обработки.

## Пресеты: разрешение имени (главная ловушка)

`--preset <spec>` разрешается так (`cli/src/main.zig:617` resolvePreset):

1. spec заканчивается `.json` → JSON-спек (parseSpecFile).
2. spec содержит `/` или заканчивается `.zon` → ZON-файл как есть.
3. Голое имя: `presets/<name>.json` (cwd!) → `presets/<name>.zon` (cwd!) →
   `test/<name>.zon` (cwd!) → **built-in** `platformDefaults` (только
   `mobile`/`desktop`/`web`, иначе UnknownPreset → exit 2).

**Built-in web ≠ `presets/web.zon`** (проверено на BoomBox): у built-in
`quantize.meshopt_compression=true`, у файлового — `false`. Из чужого cwd
bare `--preset web` даст файл с `EXT_meshopt_compression` в
`extensionsRequired`; из корня репозитория — без. Воспроизводимость:
**пинь явный путь** (`--preset /abs/presets/web.zon` или свой
`.json`/`.zon` в проекте), не полагайся на cwd. Ошибка только
FileNotFound идёт дальше по цепочке; битый файл — сразу ошибка с именем
кандидата в detail, следующего кандидата нет.

Поставляемые пресеты (все: prune → dedup → weld → join → textures →
quantize; simplify никогда не включён по умолчанию):

| Пресет | textures.format | quality | max_size | rdo | supercompression | meshopt_compression |
|---|---|---|---|---|---|---|
| `mobile` | `.astc` | 160 | 2048 | 1.0 (дефолт) | none | false |
| `desktop` | `.bc7` | 255 | 0 (=без лимита) | 0.5 | zstd | **true** |
| `web` (файл) | `.etc1s` | 128 | 1024 | 1.0 | none | false |
| `web` (built-in) | `.etc1s` | 128 | 1024 | 1.0 | none | **true** ← ловушка |

Форматы — не то, чем кажется (`runner.zig:582` modeForFormat): в KTX2
пишется либо ETC1S, либо UASTC payload; `.astc`/`.etc1s` → mode etc1s,
`.bc7`/`.uastc` → mode uastc, `.auto` → mobile/web: etc1s, desktop: uastc.
GPU транскодит в ASTC/BC7 уже на загрузке. Не обещай пользователю
«нативный ASTC payload» — его нет, есть ETC1S с ASTC-транскодом.
`auto` резолвится по target: mobile→astc, desktop→bc7, web→etc1s.

Измеренные ориентиры (эта же машина): DamagedHelmet mobile 3.6→2.35 MiB
disk, VRAM 80→13.3 MiB; BoomBox web(file) 10.1 MiB→317 KiB; BoomBox
desktop 5.5 MiB disk при VRAM 21.3 MiB (UASTC тяжелее ETC1S в разы по
VRAM, лучше качество). Текстуры — обычно главный выигрыш, −83% VRAM
(2048² RGBA+mips → ETC1S).

## Кастомные пресеты

**ZON** (`.zon`, ≤1 MiB): один struct-literal
`{ .name, .target = .mobile|.desktop|.web, .steps = .{ .{ .prune = .{} }, … } }`.
Шаги выполняются **в порядке файла**. Float только с decimal point
(`1.0`, не `1`); enum — `.etc1s`; `quality` u8 0..255, `*_bits` u5,
`max_size` u32 (0 = без даунскейла). Пропущенные параметры = дефолты
структур (см. таблицу шагов). Битый ZON → `InvalidPreset`, диагностика
zon-парсера в stderr.

**JSON-спек** (`.json`): `{"name"?: string (дефолт "custom"), "target"?:
"mobile"|"desktop"|"web" (дефолт "desktop"), "steps": [ {"<step>": {...}} ]}`
— `steps` обязателен и непуст (иначе NoSteps). Порядок **пересортировывается**
в канонический: `prune, dedup, weld, join, textures, animops, quantize,
simplify, compress` — в JSON можно писать в любом порядке.
`{"prune": null}` ≡ `{"prune": {}}`. Ошибки именуют виновника в detail:
неизвестный шаг → UnknownStep(stepname), опечатка в ключе
overrides/rules → BadParam(ключ), плохой тип поля → BadParam(шаг).
**Ловушка:** неизвестная строка format в JSON молча становится `.auto`
(и supercompression → none) — не ошибка. JSON-спек удобнее для агентов:
генерация программно, нет zon-синтаксиса.

`--strip-animations`: ставит `prune.animations=false` во **всех** prune-
шагах пресета; если prune-шага нет — создаёт его (раньше молча no-op;
теперь так только `--no-prune` после него в argv). Скины/скелет
сохраняются, треки сносятся целиком,
ноды, референсившиеся только анимациями, вычистит prune/GC writer'а.
Только с явного согласия пользователя: анимация теряется безвозвратно в
этом выводе (исходник цел). Пример из README: персонаж 28 MiB mobile →
8.3 MiB, +strip → 3.7 MiB.

## Шаги pipeline (все 9; дефолты = значения структур)

| Шаг | Параметры (дефолт) | Семантика |
|---|---|---|
| `prune` | `unused_nodes/materials/textures=true`, `animations=true` | Сносит нереференсированное; `animations=false` = strip всех треков. Writer дополнительно GC-ит всё недостижимое, op'ы могут оставлять сирот свободно. |
| `dedup` | `accessors/meshes/materials=true` | Мержит идентичное (content-hash + byte compare). |
| `weld` | `tolerance=0.0` (точный матч) | Склеивает дубли вершин по примитиву; tolerance>0 — уже приблизительно, осторожно на швах UV/нормалей. |
| `join` | `{}` (параметров нет) | Мержит примитивы с одним материалом → меньше draw calls. |
| `textures` | `format=.auto, quality=128, rdo_lambda=1.0, normal_maps_renormalize=true, generate_mips=true, max_size=0, supercompression=.none, apply_rules=false, rules=[], reencode_ktx2=false, overrides=[]` | Decode (png/jpeg/webp) → resize до max_size → basisu KTX2. Уже-KTX2 пропускается, если `reencode_ktx2=false`. Normal-map автоопределение по имени (`contains "normal"`) → linear + renormalize (если разрешено). |
| `quantize` | `position_bits=14, normal_oct=true, uv_bits=12, compress=true (legacy no-op), meshopt_compression=false` | Позиции/UV в 16-бит int, нормали октаэдрически; dequant запекается в трансформации нод. Даёт `KHR_mesh_quantization` (used+required). |
| `simplify` | `target_ratio=0.5, error_tolerance=0.001, aggressive=false, lock_borders=true, use_attributes=false, weight_normal=1.0, weight_uv=1.0` | meshoptimizer simplify. **Lossy, opt-in** — в дефолтах нет. `lock_borders` не трогает границы, `use_attributes` — seam-aware (вес ошибок нормалей/UV). Только с согласия пользователя. |
| `compress` | `{}` | Meshopt-компрессия всех пригодных view поверх финальной геометрии (включая float-аксессоры, которые quantize не тронул); уже сжатые пропускаются. Композится с quantize. |
| `animops` | `remove_constant_tracks=true, epsilon=1e-5` | Сносит **константные** каналы каналов (все значения равны ±epsilon), снапит статику ноды в константу, пустые анимации удаляет. Это НЕ strip: настоящее движение сохраняется. |

`overrides` (внутри textures): массив записей `{image?: u32 index,
name?: substring, skip, format, quality, rdo_lambda, max_size,
generate_mips, normal_map, supercompression}` — только присутствующие
поля заменяют базовые; применяются по порядку, **last match wins**;
запись без `image` и без `name` не матчит ничего; оба селектора заданы —
нужны оба (name = case-insensitive substring по name/uri).
`skip=true` оставляет байты картинки нетронутыми. Индексы — те, что
печатает `info` (`vram.images[].index`, 0-based).

`rules` (только при `apply_rules=true`, иначе игнорируются полностью):
селекторы `{slot?: base_color|normal|arm|occlusion|emissive,
name?: case-insensitive СУФФИКС stem'а, cutout?, min_side?, max_side?,
priority}` + те же поля-значения + `srgb?`. Побеждает **лучший priority**
(не первое совпадение; при равном — порядок массива; дефолтные приоритеты
идейно: skip-эвристики 90 > normal 80 > arm 70 > …). Правило с size-
bounds никогда не матчит картинку с неизвестными размерами. Пустая
запись матчит всё — catch-all только последним.

Report-поле `texture_images` (per-image `{index,name,format,skipped}`,
format=`"as-is"` у пропущенных) заполняется **только** когда есть
overrides или применённые rules; на дефолтном пути пустое — не путать с
«текстуры не обработались», смотри note шага (`N encoded, M skipped`).

Env-тюнинг текстурного энкода (для CI/памяти): `ASSETTY_TEX_OUTER`
(параллельные воркеры, кап 4), `ASSETTY_TEX_INNER` (потоки basisu внутри,
дефолт 8), `ASSETTY_TEX_BUDGET_MB` (дефолт 320 MiB суммарного in-flight;
2048²-воркер держит ~90–150 MiB). Output детерминирован побитово между
прогонами и числом потоков — ре-ран безопасен, хэши сравнимы.

## optimize: single vs batch

- Один вход: `-o out.glb` или дефолт `<stem>.opt.glb` **в cwd**.
  `-o`/`--out` только single.
- Несколько входов (>1 — уже batch): каждый → `<stem>.opt.glb` в
  `--out-dir` (создаётся) или в папку своего входа. Директорию на входе
  CLI не принимает — раскрывай glob в шелле: `assetty optimize assets/*.glb
  --preset … --out-dir out --report out/report.json`. `-o` с несколькими
  входами → exit 2 до обработки. Коллизия двух входов с одинаковым stem
  в один out-dir — молча перезапишет первый (agents: dedup по stem или
  out-dir на группу).
- Batch не останавливается на ошибках: остальные файлы обрабатываются,
  stdout в конце печатает `N ok, M failed`, **exit 0 только если все
  успешны**. Упавший шаг внутри файла (failed-шаг) batch не валит и в
  `failed` счётчик файла не попадает — только в его report-записи.
- `--report`: один вход → объект отчёта; несколько → обёртка
  `{"count","succeeded","failed","total_secs","files":[…]}` где каждый
  элемент — либо полный отчёт, либо `{"input","error"}` (error = имя
  ошибки, напр. `FileNotFound`, `OutputIsInput`). Не записать report →
  exit 2, **даже если output уже написан** (single).
- Человеческий stdout: `preset "X" target=T steps=N`, по строке на шаг
  (`[kind] applied/skipped/FAILED — note`), таблица before/after
  (triangles/vertices/draw calls/VRAM/disk с %). Для автоматики парси
  `--report`, не stdout.

Report single-объект: `{preset, target, input, output, steps[{kind,
applied, note, secs, failed?, images?}], deltas{triangles,vertices,
draw_calls,vram_bytes,disk_bytes,animations}, before{triangles,vertices,
draw_calls,vram,disk}, after{…}, texture_images[…], total_secs}`.
`deltas.X = {before, after, pct}` (pct в процентах, может быть null при
before=0). `steps[].images` — те же per-image строки, продублированные на
textures-шаге. `total_secs` — load+steps+write.

## meshopt_compression: проверка загрузчика обязательна

`quantize.meshopt_compression=true` или шаг `compress` → writer пишет
`EXT_meshopt_compression` в `extensionsUsed` **и** `extensionsRequired`:
позиции/UV — ATTRIBUTES кодек, нормали — OCTAHEDRAL фильтр, индексы —
TRIANGLES кодек; views, которые не жмутся, остаются plain. Загрузчик без
поддержки расширения обязан отказать — это спецификация, не баг.
Babylon/three.js/filament с meshopt-декодером — ок; голый glTF-загрузчик —
нет. Desktop-пресет включает meshopt, mobile/web-файлы — нет. Прежде чем
включать: подтвердить, что целевой рантайм умеет EXT_meshopt_compression.
Сомневаешься — оставляй false и говори про disk-цену выбора.

## .gltf входы

Текст `.gltf` резолвит внешние `.bin`/картинки относительно своей папки
(percent-escaped uri и `data:` поддерживаются). Пропал соседний файл →
optimize падает чисто (`external resource missing or unreadable…`,
exit 2, output не пишется), а **info при этом остаётся lenient**: counts
печатает как обычно (exit 0) — не принимай успешный info за пригодность
к optimize. Обратно: выход всегда один `.glb` без внешних ссылок.

## Выбор пресета по диагнозу

- Диск/VRAM задушены PNG/JPEG 2K (`uncompressed_embedded`, `no_mips`) →
  любой пресет (textures-шаг). Цели: web = минимальный диск/разумное
  качество; desktop = качество+VRAM (UASTC/BC7, zstd даёт −20–40% disk
  бесплатно); mobile = ASTC-транскод, max 2048.
- Нужна мобильная/веб-цель, но рантайм без meshopt → файловые
  `mobile`/`web.zon` по явному пути (не bare web — см. ловушку).
- Анимации «съедают» файл, motion не нужен → `--strip-animations`
  (с разрешения). Motion нужен, но есть константные хвосты → `animops`.
- Много треугольников/маленьких примитивов → `simplify` (+join уже есть)
  только после подтверждения: lossy. Начни с ratio 0.5, `lock_borders`
  вкл, `use_attributes` для скиновых/шовных мешей; сверь силуэт.
- Картинки уже KTX2 → textures их скипнет; перекодировка в другой формат
  только `reencode_ktx2=true` (потеря качества, осознанно).
- Мелкие/альфа-критичные текстуры → overrides `skip` или малый max_size:
  KTX2 там тяжелее исходника на диске.

Сомневаешься между пресетами — прогони все три во временные имена с
раздельными report и покажи пользователю таблицу deltas, а не угадывай.

## Ошибки (exit 2, stderr) — расшифровка

| Сообщение | Причина / действие |
|---|---|
| `no such file: <path>` | Вход/пресет-файл не найден. Проверь cwd — пути относительные. |
| `not a glTF/GLB file` | Не glb/gltf или битый заголовок. |
| `external resource missing or unreadable (is the .bin/image next to the .gltf?)` | Лежит рядом не тот сосед. Optimize строгий, info lenient. |
| `refusing to overwrite input` | `-o` строково равен входу. Дай другой путь (и помни про `./`-обход выше). |
| `unknown preset '<x>' (expected mobile/desktop/web, a .zon file or a .json spec)` | Голое имя не нашлось нигде и не built-in. |
| `preset '<x>': InvalidPreset ('<path>')` / `BadParam`/`UnknownStep` с detail | Битый пресет; detail называет файл/шаг/опечатанный ключ — чини его, не перебирай варианты вслепую. |
| `-o/--out takes a single input; use --out-dir for batch` | `-o` при нескольких входах. |
| `image N out of range (file has M)` | `--encode N` вне диапазона (textures). |

Битые GLB — чистые ошибки, без крэшей (корпус фаззнут); паника/segfault =
баг assetty, сообщай с входным файлом.

## Анти-паттерны

- Bare `assetty` / `assetty file.glb` (GUI для агента = зависание).
- `-o` в исходник, в т.ч. через `./` или симлинк (гард сравнивает строки).
- Верить exit 0 без проверки `failed` в report.
- Bare `--preset web|desktop|mobile` из случайного cwd (built-in ≠ файл,
  cwd-`presets/` может содержать чужой одноимённый пресет).
- meshopt_compression без проверки поддержки загрузчиком цели.
- simplify/strip-animations без подтверждения пользователя (lossy).
- Ожидать от `textures --encode`, что он запишет файлы или применит
  настройки пресета (хардкод etc1s/q128, только цифры).
- Считать, что single-дефолтный выход ляжет рядом со входом (он в cwd).
- Парсить human-stdout вместо `--report` JSON.

## Репозиторий assetty (когда работаешь внутри него)

- `cli/src/main.zig` — usage и CLI-семантика; `core/src/pipeline/`
  `preset.zig` (схема+дефолты+built-ins+файловые пресеты парсера),
  `spec_json.zig` (JSON-специ, канонический порядок, detail об ошибках),
  `runner.zig` (исполнение шагов, failed-семантика, textures encode,
  env-тюнинг, modeForFormat); `core/src/report_json.zig` — формат report;
  `presets/*.zon` — поставляемые пресеты; `test/noop.zon` — минимальный
  пресет (prune+dedup).
- Сборка/проверка: `zig build`, `zig build -Dapp=false` (CLI-only),
  `zig build test --summary all`. Бинарь после сборки —
  `zig-out/bin/assetty`, в PATH — `~/.local/bin/assetty` (версии могут
  расходиться; сверяй `--version` того, что запускаешь).
- GUI-приложение (`assetty` без аргументов, табы Viewer/Optimize/
  Textures/Settings, Babylon.js) — вне этого скилла; агент работает
  только через CLI-подкоманды.
