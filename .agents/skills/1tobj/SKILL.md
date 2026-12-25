---
name: 1tobj
description: >
  Работа с 1tobj CLI (src/player/src/1tobj) для Shooter/Impact: настройка локального окружения,
  своё личное игровое пространство (game space) со скриптами и обжективами для локальной разработки,
  обновление скриптов на сервере, удаление личного окружения и чистка локальных файлов.
  Использовать, когда пользователь просит "1tobj", "личное пространство shooter",
  "локал окружение 1tobj", "скопировать shooter dev", "обновить скрипт 1tobj",
  "удалить своё game space", "создать обжектив".
---

# 1tobj — локальное окружение Shooter

Пакет: `src/player/src/1tobj` (в корне репозитория). CLI: `node src/player/src/1tobj/bin/cli.js`, глобально `1tobj` (если `npm link`).

## Файлы конфигурации

Лежат в корне пакета, все в `.gitignore`:

- `.env` — `ADMIN_EMAIL/PASSWORD` (админские операции), `USER_EMAIL/PASSWORD` (владелец личного пространства).
- `config.json` — `apiBase` (`https://content.mir.1t.ru/api`), `defaultCodeLang`, опционально `basePath`. Без `basePath` корень берётся от ближайшего `.git` вверх. Переопределяется флагом `--base-path`, store — `--store` или `ONETOBJ_STORE`.
- `store.json` — рабочая копия реестра. `store.shooter.dev.json` / `store.shooter.json` — защищённые реестры dev/prod, их нельзя делать рабочими для личных операций.
- `.auth/` — кэш токенов, хэш от `apiBase`, email админа и пользователя, пути store. `auth logout` чистит кэш только текущего store.

## 1. Локальная настройка нового ворктри

```bash
cd src/player/src/1tobj
npm install                # зависимости (esbuild и т.д.)
cp .env.example .env       # заполнить реальными кредами
cp config.example.json config.json
```

Из базового чекаута можно перенести готовое: `cp -a` для `.env`, `config.json`, при необходимости `.auth`, `node_modules`.

Глобальный `1tobj` после `npm link` в ворктри будет указывать на него; если не надо менять глобальную ссылку — запускать через `node bin/cli.js`.

Не комментировать/не логировать пароли из `.env`.

## 2. Создать своё личное пространство Shooter (копия dev)

Нужен пустой реестр (имя `store.json` или `store.shooter.<name>.json`):

```json
{"auth":null,"scripts":{},"gameObjects":{},"gameSpaces":{},"objectInstances":{},"connections":{}}
```

Владелец — аккаунт из `USER_EMAIL`, поэтому сначала убедиться, что он существует в content API:

```bash
# id пользователя после входа
node bin/cli.js --store store.json auth switch user
node bin/cli.js --store store.json auth whoami
```

Если аккаунта нет в content API (`/admin/users/<id>` -> `User not found`), populate упадёт на `POST /admin/game-objects`. Создать аккаунт через `POST /auth/signup` (создаёт и auth, и content-пользователя), прописать его в `USER_EMAIL/USER_PASSWORD`. `ADMIN_*` должен иметь доступ к `/admin/*`.

Создать пространство и наполнить 10 опубликованными обжективами Shooter dev:

```bash
node bin/cli.js --store store.json game-space create <имя> --owner-id <USER_UUID>
node bin/cli.js --store store.json game-space populate
```

- Ключ пространства в store всегда сохраняется как `shooter`.
- `populate` копирует скрипты (от `USER`), game objects и object instances (через admin), пишет все ID в store. При ошибке откатывает созданное.
- Повторный запуск требует пустых `scripts`, `gameObjects`, `objectInstances`, `connections` в store; блокировка `.auth/populate-<id>.lock` снимается в `finally`, при обрыве по сети можно просто повторить.
- Dev и prod не затрагиваются: защита от канонических ID/store действует в create/populate/загрузке скриптов и личных флоу, но не во всех командах — `game-space add`, `instance create`, `script create`, `connect` не валидируют защищённые ID, передавать их вручную нельзя.
- Проверка: `node bin/cli.js --store store.json game-space list`, `script list`, `instance list`.

## 3. Обновление скриптов из локальных исходников

Пути в store относительные от `basePath` (корень репозитория/worktree).

```bash
# посмотреть пути и файлы
node bin/cli.js --store store.json script paths <name>
node bin/cli.js --store store.json script list

# залить текущие исходники в своё пространство (от USER, без --admin)
node bin/cli.js --store store.json script update <name>

# заменить/добавить пути
node bin/cli.js --store store.json script set-paths <name> src/player/src/...
node bin/cli.js --store store.json script add-path <name> src/player/src/...
node bin/cli.js --store store.json script remove-path <name> src/player/src/...
node bin/cli.js --store store.json script set-paths <name> --bundle src/player/src/.../Entry.ts
```

- Для личного пространства `script update` сам ходит от `USER` и проверяет, что скрипт принадлежит владельцу пространства. `--admin` там запрещён.
- Для concat-скриптов файлы склеиваются в порядке `paths`; для `--bundle` — esbuild от одной TS-точки входа.
- Создать новый скрипт/объект/инстанс в личном пространстве: `script create <name>` (поддерживает `--from-file`), `game-obj create <name> [runtime-name]`, `connect <script> <game-obj>`, `instance create <name> <game-obj> shooter`.

## 4. ID, типы и подключение личного пространства к клиенту

### ID и карта store

- Все ID Content API — строчные UUID через дефис, `UUID_PATTERN = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i`. `--owner-id` — UUID пользователя. `game-space add <name> [id]`, `instance create`, `instance list --remote` принимают ключ store или сырой UUID (без валидации UUID).
- В store нет поля `type`; типоподобные поля: `isObjective: true`, `runtimeName`, `codeLang`, `bundle: true`, `parameters` (JSON-объект или `null`, задаётся через `game-obj set-params` / `instance set-params`).
- Карта store (`src/player/src/1tobj/README.md:355-364`):
  - `scripts.<name>.id` — ID в `fetch('.../scripts/<ID>')`;
  - `gameObjects.<name>.id` — комментарий `// gameObjectId ...` в начале скрипта обжектива;
  - `objectInstances.<name>.id` — комментарий `// objectInstanceId ...`;
  - `gameSpaces.<name>.id` — UUID пространства (личное всегда под ключом `shooter`);
  - `connections.<gameObjectId>` — массив UUID скриптов.
- `paths` скриптов — относительно `basePath`.

### Защищённые цели и проверки

- `src/player/src/1tobj/src/services/shooter.js:13-16,24-43`: dev `6764312b-e422-4a89-af94-6dd2afd0f06e` / `store.shooter.dev.json`, prod `3768285e-72b3-4d3e-8b35-34481ea4bc93` / `store.shooter.json`.
- Защита срабатывает по имени файла store, ID пространства или пересечению любого канонического script/gameObject/objectInstance ID с каноническими store.
- Личное пространство (`requirePersonalSpace`, `requirePersonalScripts`): одно пространство с ключом `shooter`, без защищённых целей, не защищённое имя файла, владелец на сервере === `auth.userId`. `script update` для личного пространства принудительно ставит роль `user`, `--admin` запрещён.
- Заливка в dev требует явных `--store` + `--base-path` + интерактивного подтверждения (`Залить скрипты (1) в dev (<uuid>)?`); prod дополнительно требует чистый чекаут `release/shooter`.

### Включение личного пространства в клиентский конфиг

- `src/player/src/games/shooterX/gamesConfig.ts:69-71`: `const SHOOTER_GAME_SPACE_ID = isProdDeploy ? '3768285e-72b3-4d3e-8b35-34481ea4bc93' : '6764312b-e422-4a89-af94-6dd2afd0f06e';`
- `isProdDeploy` из `src/player/src/path.ts:6-10`: `process.env.NODE_ENV === 'production' && import.meta.env.VITE_PLAYER_CDN_DEV !== 'true'`. Локальный/client dev и dev-стенд идут по ветке `else`.
- Для личного пространства заменить ТОЛЬКО не-prod (`else`) значение на `gameSpaces.shooter.id` из личного `store.json` (пример личного UUID `345c7d7a-abeb-4ecb-aa70-8633d764acdf`), в рабочем дереве: не коммитить/не стейжить, не менять prod-ветку `'3768285e-72b3-4d3e-8b35-34481ea4bc93'`.
- `SHOOTER_GAME_SPACE_ID` используют `makeArenaConfig` (`:888`) и `makeDeathmatchConfig` (`:904`) — режимы Arena/Deathmatch.
- Другие захардкоженные `gameSpaceId` в этом файле — отдельные пространства: `'427d53f7-987b-4182-87da-9a508d85235e'` (game1, game2, game3, playground, animLab), `'797880b8-bcca-47f8-83f4-c1ce745e4e3e'` (Tournament), `'9e00d0ac-4d70-4553-8352-50344f02182e'` (pve, mapTest, shooter2). Их при переключении shooterX не менять.
- Клиент shooterX не загружает скрипты/обжективы по `gameSpaceId`: скрипты фетчатся по UUID скрипта; `gameSpaceId` уходит в создание комнаты (`mult/sClient.ts:106` `roomOptions.gameSpaceId`, `WebSocketGameRoom.ts:43` socket.io `query.gameSpaceId`). Достаточно изменить только `SHOOTER_GAME_SPACE_ID`.

### Чтобы изменения не применились

- Для документации/проверок не вызывать сетевые мутирующие команды: `script update`, `game-space populate`, `sync-bossdefense`, `space diff`.
- Офлайн-проверка синтаксиса скриптов: `buildScript` (`src/commands/script.js:413`) + `assertBundleParses` (`src/lib/validate.js:89`, `new Function`), либо `store check`.
- Личный UUID в `gamesConfig.ts` держать некоммитнутым (`git diff --cached` чистый); не трогать dev/prod ID, защищённые store и чужие ресурсы.
- Сетевые грабли: Node 26 `NODE_OPTIONS=--no-network-family-autoselection` + retry-прелоад `/tmp/opencode/retry-fetch.mjs` при обрывах TCP к `content.mir.1t.ru`; `.auth` общий, другой процесс может переключить его на админа — роль задавать явно (`auth switch user`, `--store store.json`).
- Глобальный `1tobj` может вести в другой ворктри и не иметь exec-бита — запускать `node <abs>/bin/cli.js` с явными `--store` и `--base-path`.

## 5. Удалить личное окружение

### Только локальная рабочая копия

```bash
node bin/cli.js --store store.json game-space remove shooter   # убрать пространство из store (сервер не трогается)
rm -f store.json .auth/*.json                                  # или вернуть store.json из git/шаблона
```

`game-space remove` меняет только локальный store. `script delete`/`game-obj delete`/`instance delete` меняют и локальный store, и сервер (удаление идёт через API, поэтому сначала убедиться, что это личное пространство, а не dev/prod).

### Полностью удалить своё пространство на сервере

Своё пространство можно удалить админским `DELETE /admin/game-spaces/<space-id>`. Для непустого пространства сначала удалить ресурсы (порядок как в откате populate): object instances -> game objects -> scripts, затем пространство. Для удаления из CLI:

```bash
# по одному из store (имена ключей смотреть в instance list / game-obj list / script list)
node bin/cli.js --store store.json instance delete <instance-key>
node bin/cli.js --store store.json game-obj delete <object-key>
node bin/cli.js --store store.json script delete <script-key>
```

Затем `DELETE /admin/game-spaces/<id>` с админским Bearer-токеном (получить через `POST $API/auth/signin` с `ADMIN_EMAIL/ADMIN_PASSWORD`), ждать 204. После — `rm` локального store/кэша. Не удалять чужие ресурсы и не запускать удаление по защищённым store/ID dev/prod.

## Полезное

- `space diff <store-a.json> <store-b.json>` — сравнить пространства по экземплярам/параметрам/хэшам.
- `store check` — сверить Shooter store-файлы с dev.
- `basePath`: `~/...` раскрывается, относительный путь разрешается от `cwd`, без `basePath` — корень репо от `.git`.
- Токены не хранятся в store (`auth: null`); `.auth` создаётся при первом входе, удаляется `auth logout`.
