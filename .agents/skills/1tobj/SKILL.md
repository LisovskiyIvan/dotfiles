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
- `config.json` — `apiBase` (`https://content.mir.1t.ru/api`), `defaultCodeLang`, опционально `basePath`. Без `basePath` корень берётся от ближайшего `.git` вверх.
- `store.json` — рабочая копия реестра. `store.shooter.dev.json` / `store.shooter.json` — защищённые реестры dev/prod, их нельзя делать рабочими для личных операций.
- `.auth/` — кэш токенов, хэш от `apiBase`, email и пути store.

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
- Повторный запуск безопасен, пока в пространстве нет экземпляров. Если прошлый запуск упал по сети — просто повторить.
- Dev и prod не затрагиваются: CLI отказывается работать с их ID и защищёнными файлами.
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

## 4. Удалить личное окружение

### Только локальная рабочая копия

```bash
node bin/cli.js --store store.json game-space remove shooter   # убрать пространство из store (сервер не трогается)
rm -f store.json .auth/*.json                                  # или вернуть store.json из git/шаблона
```

`game-space remove` и `script delete`/`game-obj delete`/`instance delete` меняют и локальный store, и сервер (удаление ресурсов идёт через API, поэтому сначала убедиться, что это личное пространство, а не dev/prod).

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
