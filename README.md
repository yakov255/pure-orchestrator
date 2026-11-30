# Pure Orchestrator pack

Оркестратор для OpenCode: главный агент не трогает файлы и не запускает команды, только ставит задачи субагентам и проверяет отчёты.

Собран и проверен на OpenCode **v2.4.2**, конфигурация в формате V2 (`action` / `resource` / `effect`).

## Что внутри

| Файл | Назначение |
| --- | --- |
| `agents/orchestrator.md` | primary-агент: `deny *`, разрешены только `subagent`, `question`, `skill`, `openchamber*` |
| `agents/researcher.md` | read-only: чтение, поиск, сеть. Без `edit`, без `shell` |
| `agents/developer.md` | исполнение: файлы, shell, MCP, Code Mode. Единственное ограничение — запуск только `researcher` и `developer` |
| `skills/orchestrator-task/SKILL.md` | шаблон задачи из пяти блоков, стандарт отчёта, порядок досылов |
| `skills/orchestrator-fork/SKILL.md` | протокол переиспользования чужой сессии через форк |
| `config/patch.json` | `experimental.subagent_depth: 3`, иначе субагент не может запустить субагента |

## Установка

```sh
git clone <repo> pure-orchestrator
cd pure-orchestrator
./install.sh --dry-run   # посмотреть план
./install.sh             # поставить
```

Куда ставится: `${XDG_CONFIG_HOME:-$HOME/.config}/opencode`. Переопределяется `OPENCODE_DIR`.

Скрипт идемпотентен: совпадающие файлы пропускает, отличающиеся не перезаписывает без `--force`, перед заменой кладёт `*.bak-<timestamp>`, `opencode.json` мержит, а не переписывает.

## Включение

Конфиг перечитывается на сохранении, перезапуск не нужен.

- выбрать `orchestrator` в переключателе агентов;
- или прописать `"default_agent": "orchestrator"` в `opencode.json`, чтобы он был основным.

`build` остаётся агентом по умолчанию, пока не поменяешь `default_agent`.

## Как это устроено

```
пользователь → orchestrator → researcher   (что и где устроено)
                            → developer    (правки, команды, проверка)
                            → проверочный прогон researcher после правок
```

Правила, на которых держится схема:

1. `orchestrator` физически не имеет инструментов исполнения. Запрет на уровне permissions, не промпта.
2. Любая задача, требующая файлов или команд, уходит субагенту.
3. Root решает: новый субагент или досыл в существующего (`sessionID`). Реестр сессий держится в разговоре.
4. Отчёт исполнителя не закрывает задачу. Нужен отдельный проверочный прогон.
5. Субагенты могут звать друг друга, но не создавать новых ролей.

## Адаптация

- **Без OpenChamber.** Правила `openchamber`, `openchamber_render`, `openchamber_knowledge` и `openchamber_*` в промпте просто не сработают: инструментов не будет. Ядро оркестратора работает на `subagent` + `question` + `skill`. Разделы про форк и память проекта можно удалить из `orchestrator.md`.
- **Свои модели.** `model` в агентах не задан, поэтому субагент наследует модель родительской сессии. Указать явно: `model: provider/model` в frontmatter.
- **Новая роль.** Скопировать `agents/developer.md`, поменять `name` файла, `description`, промпт и `permissions`. Добавить `subagent` allow в `orchestrator.md`. Второй иерархии не делать: глубина 3 уже потолок.
- **Другой MCP.** `developer` получает MCP через базовую политику, перечислять серверы не нужно. `researcher` MCP не имеет намеренно.

## Проверка после установки

```sh
opencode debug agents | grep -E 'orchestrator|researcher|developer'
```

Ожидаемо: `orchestrator` в режиме `primary`, `researcher` и `developer` в режиме `all`.

Проверить запрет на исполнение у оркестратора:

```sh
opencode run --agent orchestrator "Прочитай README.md"
```

Ожидаемо: чтения нет, задача уходит субагенту либо ответ содержит отказ. Если файл прочитан самим оркестратором — права не применились, проверять `permissions` в `debug agents`.

## Ограничения

- Форк чужой сессии работает только там, где открыт OpenChamber: `session.fork` — инструмент приложения, не OpenCode.
- `session.fork` и `session.send` принимают только агентов, способных работать сессией. Поэтому `researcher` и `developer` в режиме `all`, а не `subagent`.
- Промпт оркестратора ~5.7k символов. Дальнейшие правила лучше выносить в skills, иначе растёт цена каждого шага.
