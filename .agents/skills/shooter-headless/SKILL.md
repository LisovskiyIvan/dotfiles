---
name: shooter-headless
description: >
  Runs the ShooterX game autotest harness (src/player/src/games/shooterX/autotest) headless with a real GPU,
  so the compositor does not throttle frames. Covers AUTOTEST_HEADLESS / AUTOTEST_CHROME_ARGS, Chromium +
  ANGLE/Vulkan flags, viewport and dpr, perf baselines, CDP trace capture, scenario runs and the known traps:
  launcher wrapper flags, vsync vs uncapped rAF, v8.cpu_profiler stalls, shared Chrome profiles, npm/tsx layout.
  Use when asked to run shooter autotests, headless shooter, "чтобы композитор не троттлил", measure shooter
  fps/GPU, capture a trace of a fight, or reproduce a shooter bug with bots.
---

# ShooterX headless autotests

Harness: `src/player/src/games/shooterX/autotest` — отдельный Node-инструмент (npm + tsx + playwright-core), в сборку игры не входит.
Headless — **только через env**, CLI-флага `--headless` нет (`src/cli.ts`). Реализация: Playwright `headless:false` + явный `--headless=new`, чтобы Chromium поднял GPU (`src/window/ClientWindow.ts:343-357`).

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

Минимальный `.env` для headless с GPU:

```dotenv
# порт тот же, что у dev-сервера: 8080, 8081 или 9000
AUTOTEST_GAME_URL=http://localhost:8080/Arena.html
AUTOTEST_DATA_DIR=/home/dayme/.cache/shooter-autotest
AUTOTEST_CHROME_PATH=/usr/lib/chromium/chromium
AUTOTEST_HEADLESS=true
AUTOTEST_SCREEN=0,0,1280,720
AUTOTEST_MUTE_AUDIO=true
AUTOTEST_MATCH_LOAD_TIMEOUT_MS=240000
AUTOTEST_CHROME_ARGS=--use-gl=angle --use-angle=vulkan --ignore-gpu-blocklist --enable-features=Vulkan --run-all-compositor-stages-before-draw --force-device-scale-factor=1
```

`AUTOTEST_SCREEN` в headless задаёт viewport (`width×height` делится сеткой на окна). `AUTOTEST_DATA_DIR` обязателен и только вне репозитория; на этой машине уже есть `/home/dayme/.cache/shooter-autotest`, ~1 ГБ кэша ассетов на окно.

## Что уже включено — не дублировать

`ClientWindow.ts:13-18` всегда добавляет анти-троттлинг:

```
--disable-backgrounding-occluded-windows
--disable-renderer-backgrounding
--disable-background-timer-throttling
--enable-precise-memory-info
```

Плюс `--mute-audio` и `AUTOTEST_CHROME_ARGS` (`ClientWindow.ts:358-362`). Headless добавляет `--headless=new`, viewport по окну и `dpr=1`.

## Запуски

```bash
# сценарии-проверки правил, 3 окна, ~20 мин
npm run scenarios
npm run scenarios -- --only respawn-timer,medic-kit

# замер производительности: одно окно на весь экран, пустая карта, 300 кадров
npm run perf -- --save before
npm run perf -- --compare before        # пишет <DATA_DIR>/perf/<name>-vs-before.md

# трасса боя: окна уже играют, снимаем CDP-трейс с agentA
npx tsx src/ctl.ts agentA trace 20      # секунд; файл <run>/console/<target>-<ts>.trace.json
npx tsx src/ctl.ts help

# свободная игра / долгий прогон
npm start -- --brain free --duration 10m
npm run play -- --hours 6
```

`tsx` глобально не стоит — только `npx tsx` или `./node_modules/.bin/tsx`.

Фоновые env-переменные варианты:

```bash
AUTOTEST_HEADLESS=true npm run scenarios
# принудительно на dGPU (панель висит на iGPU, RTX 5070 через PRIME):
__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia \
__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json \
AUTOTEST_HEADLESS=true npm run perf -- --save before
```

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
- **Один прогон за раз**: `start`, `play`, `scenarios`, `console` делят профили Chrome. Параллельный запуск = занятые профили и мусор в журналах.
- **Не править код игры во время прогона** — Vite перезагружает страницы, прогон рассыпается (`autotest/AGENTS.md`).
- **Окклюзия**: headed-окно, ушедшее за другое, перестаёт презентовать кадры. Анти-троттлинг флаги это закрывают, но перф-цифры всё равно снимать в headless или на видимом окне.
- **`v8.cpu_profiler`** в jank-трейсе даёт одноразовый стоп ~563 мс, 33 дропа и 1 long task. Для jank-трейсов категорию не включать.
- **Тяжёлые трассы**: сырой JSON 200–900 МБ (сжимать gzip, разбирать `chperf --frames/--jank/--stackfiles`). 0-байтный файл = `Tracing.end` не дождались / буфер переполнен.
- **Профили**: `killChromeByProfile()` чистит зависший Chrome сам; если остался мусор — `pkill -f "$AUTOTEST_DATA_DIR/profiles"`.
- **Порт**: 8080/8081/9000 — любой, но всегда `--strictPort` и тот же порт в `AUTOTEST_GAME_URL`. Без `--strictPort` Vite молча уедет на следующий порт, автотест откроет пустоту. URL можно перебить на один запуск: `AUTOTEST_GAME_URL=http://localhost:9000/Arena.html npm run perf -- --save x`. Пульт — 8790.

## Сравнение перф-чисел

- Headless и headful **не смешивать** в одном `--compare`: на RTX 5070 median FPS 97 (headful) против 103–109 (headless) — разница только в стоимости презентации.
- Мерить на одном и том же `AUTOTEST_SCREEN`, одной карте (`Arena` / `ArenaFast` / `ArenaSuperFast`) и одном наборе флагов.
- `npm run perf` пишет `<DATA_DIR>/perf/<name>.json` и `-vs-<base>.md`: CPU `scene.render`, p90, GPU timer, draw calls, triangles, программы, активные меши, память.

## Проверки перед «готово»

```bash
npm run typecheck            # tsc --noEmit для автотеста
npm run doccheck             # если менял скрипты/флаги/env — доки обязаны совпасть
```

Для игры: `tsrs --noEmit -p src/player/src/games/shooterX/tsconfig.shooter.json` (autotest в этот конфиг не входит).

## Источники цифр

Сессии OpenCode `ses_dcfd52696ffeTDZ7HyWcNGp6hy`, `ses_dbe053608ffcXMVpGQXUvxwTB6`, `ses_dbdfbacdaffd3IyQTbe9PeHwFd`; agy `3e74aa2b-2c80-4d99-a950-6fad27b088f7` (steps 927–1231, 2072, 4312). Код: `autotest/src/window/ClientWindow.ts`, `src/env.ts:28-29`, `src/console/traceCommand.ts`, `USAGE.md`, `.env.example:24-28`.
