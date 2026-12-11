---
name: shooter-headless
description: >
  Runs the ShooterX game autotest harness (src/player/src/games/shooterX/autotest) headless with a real GPU,
  so the compositor does not throttle frames. Standard setup is ONE Chrome window with 9 server bots
  (5v5 room, 10 characters) — never more than 2 windows for tests/perf. Covers
  AUTOTEST_WINDOWS=1 / AUTOTEST_HEADLESS / AUTOTEST_CHROME_ARGS, Chromium + ANGLE/Vulkan flags, viewport
  and dpr, exact perf measurement (CPU scene.render ms, GPU timer + nvidia-smi, JS heap, texture/geometry
  VRAM), perf baselines, combat measurement via probeVatBots, CDP trace capture on the console, asset
  audit, the 60 Hz compositor ceiling trap, and known traps: default 4 windows when AUTOTEST_WINDOWS is
  unset, launcher wrapper flags, vsync vs uncapped rAF, v8.cpu_profiler stalls, shared Chrome profiles.
  Use when asked to run shooter autotests, headless shooter, "чтобы композитор не троттлил", measure
  shooter fps/CPU/GPU/memory, capture a trace of a fight, first-grenade/first-death jank, or reproduce a
  shooter bug with bots.
---

# ShooterX headless autotests

Harness: `src/player/src/games/shooterX/autotest` — отдельный Node-инструмент (npm + tsx + playwright-core), в сборку игры не входит.
Headless — **только через env**, CLI-флага `--headless` нет (`src/cli.ts`). Реализация: Playwright `headless:false` + явный `--headless=new`, чтобы Chromium поднял GPU (`src/window/ClientWindow.ts:343-357`).

## Железное правило: одно окно

- **В тестах и замерах — ровно 1 окно Chrome.** Больше двух окон не запускать никогда; второе окно — только когда сценарий сам требует второго клиента (rejoin, late-join, запись боя наблюдателем) и только с согласия разработчика.
- **Состав комнаты ≠ окна.** «5×5» — это 10 персонажей в комнате: 1 окно `agentA` + 9 серверных ботов (`--bots`, `fillWithBots`). Серверные боты дают полный бой 5 на 5 внутри одного клиента; лишние окна Chrome только делят CPU/GPU между клиентами, режут viewport сеткой, умножают загрузку и делают цифры несравнимыми с реальной одной игрой.
- **Почему агенты раньше запускали лишнее:** без `AUTOTEST_WINDOWS` дефолт — 4 окна (`config.json: defaultWindows=4`, в `.env.example` тоже `AUTOTEST_WINDOWS=4`); `npm run console` по умолчанию — 2+1; `npm run scenarios` всегда идёт на 3 окнах (2 на 1). Голый `npm start`/`npm run play` без явного числа окон = 4 окна. Это не дефолт — это мина.
- Защита в глубину, всегда оба слоя: `AUTOTEST_WINDOWS=1` в `.env` **и** явный флаг в команде (`--windows 1` у `start`/`play`; у `console` — `--attackers 1 --defenders 0`). `npm run perf` и `probeVatBots` число окон игнорируют — там хардкод 1 окно (`perfMode.ts:50`, `probeVatBots.ts:48`).
- Перед любыми цифрами проверить состав: `npx tsx src/ctl.ts run status` — список окон обязан быть `[agentA]`, персонажей в матче — 10 (`probeVatBots` это проверяет сам и падает при `<10`, `probeVatBots.ts:63-64`). Увидел больше окон — остановить прогон, цифры не засчитывать.
- Один прогон за раз: `start`, `play`, `scenarios`, `console`, `perf`, `probe*` делят профили Chrome. Параллельно = занятые профили и мусор в журналах.
- Тяжёлый запуск (даже 1 окно с ботами — минуты полной загрузки машины) — с согласия разработчика (`autotest/AGENTS.md`, правило 2).

## Быстрый старт

```bash
# 1. дев-сервер (терминал 1). Порт обязан совпасть с AUTOTEST_GAME_URL.
#    8081 — дефолт Vite; 8080 и 9000 — как в прошлых прогонах.
cd src/player && npm run dev -- --port 8080 --strictPort
curl -sf http://localhost:8080/Arena.html >/dev/null && echo ok

# 9000, если 8080 занят (или снимаешь baseline со старого дерева):
# cd src/player && npm run dev -- --port 9000 --strictPort
# curl -sf http://localhost:9000/Arena.html >/dev/null && echo ok

# 2. автотест (терминал 2)
cd src/player/src/games/shooterX/autotest
npm install                 # один раз, зависимости отдельные от player
cp -n .env.example .env     # один раз, потом править
```

Минимальный `.env` для headless с GPU (1 окно — обязательно):

```dotenv
# порт тот же, что у dev-сервера: 8080, 8081 или 9000
AUTOTEST_GAME_URL=http://localhost:8080/Arena.html
# ровно одно окно; без строки дефолт — 4 окна из config.json
AUTOTEST_WINDOWS=1
AUTOTEST_DATA_DIR=/home/dayme/.cache/shooter-autotest
AUTOTEST_CHROME_PATH=/usr/lib/chromium/chromium
AUTOTEST_HEADLESS=true
AUTOTEST_SCREEN=0,0,1280,720
AUTOTEST_MUTE_AUDIO=true
AUTOTEST_MATCH_LOAD_TIMEOUT_MS=240000
AUTOTEST_CHROME_ARGS=--use-gl=angle --use-angle=vulkan --ignore-gpu-blocklist --enable-features=Vulkan --run-all-compositor-stages-before-draw --force-device-scale-factor=1
```

`AUTOTEST_SCREEN` в headless задаёт viewport (`width×height` делится сеткой на окна — при 1 окне это размер окна целиком). `1280×720` фиксирован для сравнимости с baseline-цифрами ниже; другой размер = другие цифры, не смешивать в `--compare`. `AUTOTEST_DATA_DIR` обязателен и только вне репозитория; на этой машине уже есть `/home/dayme/.cache/shooter-autotest`, ~1 ГБ кэша ассетов на окно.

## Что уже включено — не дублировать

`ClientWindow.ts:13-18` всегда добавляет анти-троттлинг:

```
--disable-backgrounding-occluded-windows
--disable-renderer-backgrounding
--disable-background-timer-throttling
--enable-precise-memory-info
```

Плюс `--mute-audio` и `AUTOTEST_CHROME_ARGS` (`ClientWindow.ts:358-362`). Headless добавляет `--headless=new`, viewport по окну и `dpr=1`. Эти флаги снимают троттлинг фона/окклюзии, но **не** снимают потолок презентации композитора в headful-режиме — см. «Потолок 60 Гц» ниже.

## Стандартные сценарии

### A. Рендер и загрузка без боя: `npm run perf`

Одно окно на весь экран, комната с хозяином-наблюдателем **без ботов**, пустая карта, 4 точки камеры, по умолчанию `Arena` + `ArenaFast`, 300 кадров на точку, 2 обхода. Это замер цены карты/рендера, эффекты боя сюда не входят.

```bash
npm run perf -- --save before                          # ветка «до»
npm run perf -- --compare before                      # ветка «после»: <DATA_DIR>/perf/<name>-vs-before.md
npm run perf -- --mode Arena,ArenaFast,ArenaSuperFast --save before   # side-by-side по режимам
```

Первый прогон на холодном профиле скачивает ассеты — это прогрев, не замер: перед сохраняемым baseline сделать один холостой прогон (или повторно `--save` тем же именем после прогрева). `settleTimedOut=true` в JSON = догрузка не утихла, ресурсы неполные — прогон недействителен.

### B. Боевой замер 5×5: `probeVatBots` (стандарт для FPS/кучи в бою)

Одно окно, комната «Кол-во мест в команде» = 5 и «Заполнять комнату ботами» = Да — итого 10 персонажей: `agentA` + 9 серверных ботов. Скрипт ждёт начала раунда и всех 10 персонажей (при меньшем числе падает — цифры не выдумывать), 150 с боя пишет штатную телеметрию (`metrics.jsonl`: FPS, куча, меши, материалы, текстуры, подписчики, долгие задачи), итог — `runs/research/vatBots-<Unix-время>.json`: медиана FPS, худшие 5 %, максимум кучи, счётчики сцены, долгие задачи (`probeVatBots.ts:15,41-48,94-118`).

```bash
npx tsx src/research/probeVatBots.ts 150 5            # [сек] [в команде]; страница — из AUTOTEST_GAME_URL
AUTOTEST_GAME_URL=http://localhost:8080/Arena.html npx tsx src/research/probeVatBots.ts 150 5   # перебить страницу на один запуск
```

### C. Конкретный ивент (первая граната, первая смерть, босс): пульт + трейс

Когда нужна просадка именно события, а не средний бой: пульт на 1 окно с ботами, действия агента из `ctl`, трейс/профиль строго вокруг ивента. Так снимались первая HE-граната и первая смерть на `Arena`/`ArenaFast` с 9 ботами + `agentA` (AGY `59d099b6`).

```bash
npm run console -- --attackers 1 --defenders 0 --bots --players-per-team 5 --page ArenaFast.html
# пульт жив, пока не: npx tsx src/ctl.ts run stop
npx tsx src/ctl.ts run status                        # окна=[agentA], в матче 10 персонажей, раунд идёт
npx tsx src/ctl.ts agentA trace 8                    # трейс Chrome (главный поток, композитор, GPU) вокруг ивента
npx tsx src/ctl.ts agentA cpuprofile 20              # CPU-профиль окна: мс на кадр + верх функций self-time
npx tsx src/ctl.ts agentA gc                         # куча JS после GC — замер памяти до/после ивента
```

Трейсы пишутся в `<run>/console/agentA-<ts>.trace.json`, профили — туда же (`.cpuprofile`), разбор — `chperf` (`--frames`/`--jank`/`--stackfiles`), сырой JSON тяжёлый (200–900 МБ) — сжимать gzip. Условие ивента обязано сверяться по данным (`grenades=1`, `HP → 0`, босс атаковал): не случилось — попытка не считается, выводов нет (`autotest/AGENTS.md`, правило 3). Смысл замера события — сравнение **первого** возникновения со **вторым** в том же прогоне (холодные шейдеры/эффекты против прогретых).

### D. Память/VRAM в глубину: аудит ассетов

`npm run perf` даёт итоги по видеопамяти; состав и топ — аудит игры на одном окне (матч не начинается, ждёт догрузки хаба кроме onDemand): `npx tsx src/research/probeAssetAudit.ts base` → `runs/research/assetAudit-<метка>.json` (текстуры по VRAM, дубли по GPU-аллокациям, неиспользуемые, сеть по расширениям).

### E. Исключения и длинные прогоны

```bash
# свободная игра (1 окно + серверные боты, состав сверять по run status):
npm start -- --brain free --windows 1 --duration 10m --seed 424242
# долгий прогон — только с согласия разработчика и явно с --windows 1:
npm run play -- --hours 6 --windows 1
```

- `--players-per-team` работает **только у `console`** (`console.ts:113`); у `start`/`play` флаг парсится, но молча игнорируется — состав там из `config.json → room.playersPerTeam` или запомненного лобби игры; не сошлось с 10 персонажами — для боевого замера брать `probeVatBots`/`console`, а не этот путь.
- `--defenders 0` валиден тоже только у `console`; у `start`/`play` парсер требует ≥1 — там `--windows 1`.
- `npm run scenarios` — **не дефолтный тест агента**: внутри всегда 3 окна (2 на 1), ~20 мин, машина занята целиком (`USAGE.md:322`). Запускать только по явному запросу «проверь сценариями», никогда как perf-замер и никогда параллельно с чем-либо.
- `--fight-observer on` добавляет второе окно наблюдателя — под правило «максимум 2 и только по делу».

## Как мерить точно: CPU, память, GPU

| Вопрос | Инструмент | Метрика | Не путать |
|---|---|---|---|
| CPU кадра | `npm run perf` | медиана и p90 собственного времени `scene.render`, мс | не FPS и не время кадра целиком |
| CPU в бою/ивент | `ctl cpuprofile`, трейс, штатный `cpu.jsonl` в прогоне | мс на кадр, self-time топа функций, доля GC/idle | профиль с шагом 100 мкс ≠ трейс с `v8.cpu_profiler` (см. ловушки) |
| GPU-работа кадра | `npm run perf` | GPU-таймер `EXT_disjoint_timer_query_webgl2` вокруг `scene.render`, мс | на быстрой видеокарте это скорее подача команд, чем работа GPU |
| Загрузка GPU, % | `npm run perf` сам (nvidia-smi, выборка 100 мс, среднее) или вручную `nvidia-smi` | среднее % за точку | системная цифра: при >1 окна неатрибутируема |
| Draw calls, треугольники, проходы, программы, активные меши | `npm run perf` (перехват WebGL в странице) | медианы за кадр по всем проходам | в бою снимать только Spector/gprof-захватом кадра |
| JS-куча | `npm run perf` (после GC), телеметрия прогона, `ctl gc` | МБ | это не RSS процесса и не VRAM |
| VRAM текстур/геометрии | `npm run perf` (аудит ассетов игры по всем GPU-аллокациям), `probeAssetAudit` для топа | МБ: текстуры всего / вне сцены (контейнеры, RTT) / геометрия | Spector-захват после создания текстур VRAM не даёт — только draws/uploads |
| Долгие задачи / дропы | `report.md`, `metrics.jsonl`, трейс через `chperf --jank` | шт, макс мс, worst frame, кадры >50 мс | в headful часть дропов — композитор, не игра |

Внешний системный замер поверх игры (только при 1 окне и закрытых тяжёлых GPU-приложениях):

```bash
nvidia-smi -L                                        # есть ли утилита; без неё в perf JSON gpuUtilization=null
nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw --format=csv -l 1
free -h                                              # своп во время прогона = прогон недействителен
```

## Потолок 60 Гц и троттлинг: как не мерить мимо

- Headful-окно презентует кадры через композитор: частота упирается в потолок дисплея/композитора (~60 Гц в парных замерах AGY: средний FPS одинаков «до» и «после», выигрыш не виден) и в окклюзию (окно за другим — кадров нет). В таком режиме FPS **не измеряет** оптимизацию ниже 16,7 мс/кадр.
- Headless (`--headless=new`) убирает презентацию и окклюзию из уравнения: сравнивать **миллисекунды** (CPU `scene.render`, GPU-таймер, worst frame/long tasks в трейсе), а не FPS. FPS допустим только как sanity-проверка «не software» (таблица ниже) и в throughput-режиме с `--disable-gpu-vsync --disable-frame-rate-limit` — отдельной серией, никогда не мешать в одном `--compare` с обычными прогонами.
- Headless и headful **не смешивать** в одном `--compare`: на RTX 5070 median FPS 97 (headful) против 103–109 (headless) — разница только в стоимости презентации.
- Для jank-трейсов обязателен `--run-all-compositor-stages-before-draw` (уже в рабочем наборе): без него кадр главного потока не привязан к композитору, дропы и long tasks считаются неверно.
- Встроенные категории трейса пульта правильные (`devtools.timeline`, `v8.execute`, `v8.gc`, `cc`, `gpu`, `viz` — без CPU-профайлера). Если снимаешь трейс руками в DevTools — категорию `v8.cpu_profiler` для jank не включать: она даёт одноразовый стоп ~563 мс, 33 дропа и 1 long task-призрак. CPU-профиль — отдельно командой `cpuprofile`.

## Методика сравнения

- A/B/A: baseline `--save before` на «до», `--compare before` на «после»; разница в пределах шума — повторить «до» ещё раз и смотреть медиану. Шум метрики — наибольшее из порога (CPU 0,5 мс, GPU-таймер 0,5 мс, загрузка GPU 5 %, куча 30 МБ, VRAM 5 МБ, счётчики 0) и разброса обходов обоих прогонов (`perfCompare.ts`, `USAGE.md:404-408`); «⚠» в отчёте = разница больше шума. В JSON зафиксированы ветка и коммит прогона — сравнивать только осмысленные пары.
- Всегда одинаково: `--headless`, тот же `AUTOTEST_SCREEN`, та же страница/режим (`Arena`/`ArenaFast`/`ArenaSuperFast`), тот же состав (10 персонажей в бою; пустая карта в `perf`), тот же набор флагов, прогретый профиль.
- Недействительные прогоны (цифры в отчёт не идут): software-рендер (CPU кадра 25+ мс), `settleTimedOut=true`, персонажей <10, ивент не случился (0 гранат/смертей/атак босса), страница зависла (`page-hang`), своп в `free`, другой GPU-процесс грузит видеокарту, холодный первый прогон.

## Проверка, что GPU реально используется

По `npm run perf` CPU-времени кадра (RTX 5070, 1280×720):

| бэкенд | CPU кадра |
|---|---|
| headless ANGLE/Vulkan | 3.9–4.8 ms |
| headful (норма) | 3.4–4.1 ms |
| неверный бэкенд / софт | 25.6–26.9 ms |

25+ ms = ушли в software (llvmpipe/SwiftShader) или не тот GL-бэкенд. Не «оптимизировать» такой прогон — перезапустить с правильными флагами.

## Флаги: что можно, что нельзя

Рабочий набор (проверен на шутере):

```
--use-gl=angle --use-angle=vulkan --ignore-gpu-blocklist --enable-features=Vulkan
--run-all-compositor-stages-before-draw --force-device-scale-factor=1
```

- `--run-all-compositor-stages-before-draw` — обязателен для jank/трейсов: без него main-thread кадр не привязан к композитору, дропы и long tasks считаются неверно.
- `--disable-gpu-vsync --disable-frame-rate-limit` — **только** для throughput-бенчмарка. В трассе дают ~350 rAF/с и 865 МБ JSON вместо 60/с и 70 МБ.
- `--enable-features=Vulkan` ломает скриншоты (белый canvas) в screenshot-пробах чужих харнессов — там брать `--disable-features=Vulkan`. Для perf-прогонов шутера Vulkan нужен, скриншоты автотест не снимает.
- Запрещено: `--enable-unsafe-swiftshader`, `DRI_PRIME=1`, `--disable-gpu-compositing`, `--in-process-gpu`, `--ozone-platform=wayland`, `--no-sandbox` (sandbox в коде включён).

## Ловушки

- **`/usr/bin/chromium` — bash-обёртка**, подмешивает `~/.config/chromium-flags.conf`: `--ozone-platform=x11`, `--force-device-scale-factor=1.6`, расширения Omarchy. Это ломает фиксированный `dpr=1`. Указывать настоящий бинарник: `AUTOTEST_CHROME_PATH=/usr/lib/chromium/chromium`.
- **Не менять `headless:false` на `true`** в `ClientWindow.ts` — Playwright-овый headless не поднимает GPU/Vulkan, получите software-рендер.
- **Xvfb не нужен** и на шутере не проверялся: `--headless=new` работает с `DISPLAY=:0` / Wayland-сессией. Xvfb оставить как fallback для headed-режима, а не как основной путь.
- **Не править код игры во время прогона** — Vite перезагружает страницы, прогон рассыпается (`autotest/AGENTS.md`).
- **Окклюзия**: headed-окно, ушедшее за другое, перестаёт презентовать кадры. Анти-троттлинг флаги это закрывают, но перф-цифры всё равно снимать в headless или на видимом окне.
- **`v8.cpu_profiler`** в jank-трейсе даёт одноразовый стоп ~563 мс, 33 дропа и 1 long task. Для jank-трейсов категорию не включать; пультовому `trace` она и так не входит.
- **Тяжёлые трассы**: сырой JSON 200–900 МБ (сжимать gzip, разбирать `chperf --frames/--jank/--stackfiles`). 0-байтный файл = `Tracing.end` не дождались / буфер переполнен.
- **Профили**: `killChromeByProfile()` чистит зависший Chrome сам; если остался мусор — `pkill -f "$AUTOTEST_DATA_DIR/profiles"`.
- **Порт**: 8080/8081/9000 — любой, но всегда `--strictPort` и тот же порт в `AUTOTEST_GAME_URL`. Без `--strictPort` Vite молча уедет на следующий порт, автотест откроет пустоту. URL можно перебить на один запуск: `AUTOTEST_GAME_URL=http://localhost:9000/Arena.html npm run perf -- --save x`. Пульт — 8790.
- **Spector/gprof по VRAM врёт**, если захват начат после создания текстур: валидны только draws/uploads активной сцены, объём памяти считать `perf`/`probeAssetAudit`.

## Проверки перед «готово»

```bash
npm run typecheck            # tsc --noEmit для автотеста
npm run doccheck             # если менял скрипты/флаги/env — доки обязаны совпасть
```

Для игры: `tsrs --noEmit -p src/player/src/games/shooterX/tsconfig.shooter.json` (autotest в этот конфиг не входит).

## Источники цифр

OpenCode: `ses_dcfd52696ffeTDZ7HyWcNGp6hy` (трейс 5v5, артефакт `v8.cpu_profiler`), `ses_da5a7beb2ffe4b4PgtjQLXveI1` (`.env` на 1 окно + пульт `--attackers 1 --defenders 0 --bots`), `ses_da5ab8103ffeXDhQ07vDECbMde` (состояние харнесса, дефолты окон), `ses_da53863c1ffeA67Sp5WKFicPyF` (критерии валидного прогона боя, отброс подвешенных), `ses_da4fcd569ffeXjSI5I2w83SjdI` (создание скилла).
Antigravity (agy): `59d099b6-e13c-4eb9-9f71-7660b1f3592e` (пульт 1 окно + 9 ботов, трейсы первой HE/смерти, парный 1×1 у потолка 60 FPS, boss2-валидность), `54636230-be01-4c66-8211-4ded6b580c5d` (VRAM baseline side-by-side Arena/ArenaFast/ArenaSuperFast), `3e74aa2b-2c80-4d99-a950-6fad27b088f7` (steps 927–1231, 2072, 4312).
Код: `autotest/src/window/ClientWindow.ts:13-18,343-362`, `src/env.ts:24-29`, `src/config.ts:192-196`, `src/console.ts:96-113`, `src/console/traceCommand.ts:7-20`, `src/console/cpuProfileCommand.ts`, `src/perf.ts:17,49-62`, `src/perf/perfMode.ts:49-50`, `src/perf/perfCompare.ts:15-31`, `src/research/probeVatBots.ts:15,41-64`, `src/research/probeAssetAudit.ts:13-20`, `USAGE.md:159,252,283,322,383-408`, `CONSOLE.md:58-64`, `autotest/AGENTS.md` (правила 2–3).
