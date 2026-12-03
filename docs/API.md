# Rubium API Reference (Go Backend)

> 🆕 — новый | 🔧 — изменился | ✅ — без изменений

## Общая информация

| Параметр      | Значение                                          |
| --------------------- | --------------------------------------------------------- |
| Базовый URL    | `http://localhost:8080`                                 |
| Прокси (Python) | `http://localhost:5080` → проброс `/api/v1/*` |
| Формат          | JSON                                                      |
| Версия API      | v1                                                        |
| Кодировка    | UTF-8                                                     |

### Ограничения

| Параметр                                  | Значение                                                        |
| ------------------------------------------------- | ----------------------------------------------------------------------- |
| Максимум заданий за запрос | 100 (`limit` capped)                                                  |
| Максимальный размер тела    | 1 MB                                                                    |
| Таймаут подключения             | 10s (read header), 30s (read/write), 120s (idle)                        |
| Retry на Supabase                               | Макс. 2 ретрая, exponential backoff (200ms → 400ms → 800ms) |
| Retry на 5xx                                    | Да                                                                    |
| Retry на 4xx                                    | Нет                                                                  |

### CORS

Разрешённые origins: `localhost:5500`, `localhost:5501`, `localhost:5080`, `localhost:3000` (и 127.0.0.1)

Методы: `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `OPTIONS`

---

## Эндпоинты

### GET /health ✅

```json
{ "status": "ok" }
```

---

## Задания (Tasks)

### GET /api/v1/tasks 🔧

**Параметры:**

| Параметр | Тип  | Обязательный | Описание                                                                                                                              |
| ---------------- | ------- | ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `subject`      | string  | Да                     | `math`, `russian`, `physics`, `chemistry`, `biology`, `history`, `social_studies`, `english`, `literature`, `informatics` |
| `exam_type`    | string  | Нет                   | `EGE`, `OGE`, `university`                                                                                                              |
| `level`        | string  | Нет                   | `9`, `10`, `11`, `bachelor_1`                                                                                                         |
| `topic`        | string  | Нет                   | Тема                                                                                                                                      |
| `difficulty`   | integer | Нет                   | Сложность 1-5 (фильтр ≤)                                                                                                      |
| `task_number`  | integer | Нет                   | Номер задания                                                                                                                     |
| `tags`         | string  | Нет                   | Теги через запятую                                                                                                            |
| `limit`        | integer | Нет                   | По умолчанию 1, максимум 100                                                                                               |

**Ответ (200):**

```json
{
  "count": 2,
  "tasks": [
    {
      "id": "02be48bf-1638-4c62-98e9-8c953618e790",
      "content": "Найдите $\\sin \\alpha$, если $\\cos \\alpha = \\frac{3}{5}$",
      "answer": "\\frac{4}{5}",
      "solution": "$\\sin \\alpha = \\sqrt{1 - \\cos^2 \\alpha} = \\frac{4}{5}$",
      "subject": "math",
      "topic": "Тригонометрия",
      "level": "11",
      "exam_type": "EGE",
      "difficulty": 2,
      "task_number": 6,
      "task_type": "fipi",
      "tags": ["тригонометрия", "основное_тождество"],
      "created_at": "2026-07-30T12:08:29.48185+00:00"
    }
  ]
}
```

### GET /api/v1/tasks/:id 🔧

**Ответ (200):**

```json
{ "task": { ... } }
```

**404:** `{ "error": "задание не найдено" }`

### POST /api/v1/check ✅

**Тело:**

```json
{ "task_id": "uuid", "answer": "4/5" }
```

**Ответ:**

```json
{ "correct": true, "correct_answer": "\\frac{4}{5}", "explanation": "..." }
```

---

## Тетради (Notebooks) 🔧

Все требуют `Authorization: Bearer <token>`.

Тетрадь хранится как JSONB — разделы и страницы внутри поля `content`. Никаких отдельных таблиц для sections/pages.

### GET /api/v1/notebooks

**Параметры:** `is_public` (bool, опционально)

**Ответ (200):**

```json
{
  "notebooks": [
    {
      "id": "uuid",
      "title": "Тригонометрия ЕГЭ",
      "description": "Конспект по тригонометрии",
      "color": "#A78BFA",
      "tags": ["math", "EGE", "11"],
      "is_public": false,
      "sections_count": 3,
      "pages_count": 12,
      "views_count": 0,
      "copies_count": 0,
      "average_rating": 0,
      "ratings_count": 0,
      "created_at": "...",
      "updated_at": "..."
    }
  ]
}
```

### POST /api/v1/notebooks

**Тело:**

```json
{
  "title": "Тригонометрия ЕГЭ",
  "description": "Конспект по тригонометрии",
  "color": "#A78BFA",
  "tags": ["math", "EGE", "11"],
  "is_public": false,
  "user_id": "uuid"
}
```

| Поле        | Тип        | Обязательный | По умолчанию |
| --------------- | ------------- | ------------------------ | ----------------------- |
| `title`       | string        | Да                     | —                      |
| `description` | string        | Нет                   | —                      |
| `color`       | string        | Нет                   | `#A78BFA`             |
| `tags`        | []string      | Нет                   | `[]`                  |
| `is_public`   | bool          | Нет                   | `false`               |
| `user_id`     | string (uuid) | Да                     | —                      |

**Ответ (201):** `{ "notebook": { ... } }`

### GET /api/v1/notebooks/:id

Приватные — только владельцу, публичные — всем.

**Ответ (200):**

```json
{
  "notebook": {
    "id": "uuid",
    "title": "Тригонометрия ЕГЭ",
    "description": "Конспект по тригонометрии",
    "color": "#A78BFA",
    "tags": ["math", "EGE"],
    "is_public": true,
    "content": {
      "sections": [
        {
          "id": "uuid",
          "title": "Основные формулы",
          "pages": [
            {
              "id": "uuid",
              "title": "Формулы приведения",
              "content": { "type": "doc", "content": [] },
              "created_at": "...",
              "updated_at": "..."
            }
          ]
        }
      ]
    },
    "views_count": 42,
    "copies_count": 5,
    "created_at": "...",
    "updated_at": "..."
  }
}
```

### PUT /api/v1/notebooks/:id

Только владелец. Все поля опциональны.

**Тело:**

```json
{
  "title": "Новое название",
  "description": "Новое описание",
  "color": "#F472B6",
  "tags": ["math", "EGE"],
  "is_public": true
}
```

**Ответ:** `{ "message": "тетрадь обновлена" }`

### Совместное редактирование

Перед выпуском API и редактора примени в Supabase [миграцию совместного редактирования](../api/migrations/001_notebook_collaboration.sql) и [ограничение на одного соавтора](../api/migrations/002_limit_notebook_editors.sql). Если тетрадь уже имеет несколько соавторов, владелец должен отозвать лишние доступы перед второй миграцией.

- `GET /api/v1/notebooks/:id/edit` возвращает `title`, `content` и `can_manage` владельцу или соавтору. Маршрут работает и для приватных тетрадей.
- `PUT /api/v1/notebooks/:id/editors/:editor` выдаёт или отзывает доступ. Только для владельца. В пути указывается ID профиля `rubium_users.id`, в теле передаётся `{"enabled":true}` или `{"enabled":false}`.
- `PUT /api/v1/notebooks/:id/edit` принимает правки текста от владельца и соавторов. Каждая правка в массиве `pages` передаёт `section_id`, `page_id`, исходное значение `base` и новое значение `content`. Владелец также может отправить `base` и `replacement` для замены структуры тетради. Оба поля в этом случае содержат снимки документа.

Открытый редактор проверяет изменения каждые две секунды. Одновременно редактировать тетрадь могут владелец и один соавтор. При попытке добавить второго соавтора, при несовпадении исходного текста или исходной структуры сервер возвращает HTTP 409. Сохранения на разных страницах объединяются. Старые запросы `PUT /notebooks/:id` с полем `content` возвращают HTTP 409.

Тесты редактора запускаются из корня проекта командой `node --test frontend/src/api/notebookEdits.test.js`. Для проверки SQL используй пустую тестовую базу PostgreSQL с правами на создание ролей.

```sh
psql -v ON_ERROR_STOP=1 -f api/migrations/tests/notebook_collaboration_fixture.sql -f api/migrations/001_notebook_collaboration.sql -f api/migrations/002_limit_notebook_editors.sql -f api/migrations/tests/notebook_collaboration.sql
```

### DELETE /api/v1/notebooks/:id

Только владелец.

**Ответ:** `{ "message": "тетрадь удалена" }`

### POST /api/v1/notebooks/:id/copy

Скопировать публичную тетрадь себе. Увеличивает `copies_count` оригинала.

**Ответ (201):** `{ "notebook": { "id": "new-uuid", "title": "Тригонометрия ЕГЭ (копия)", ... } }`

---

## Рейтинг (Rating) 🔧

### POST /api/v1/notebooks/:id/rate

Только для публичных тетрадей, не своей.

**Тело:** `{ "rating": 4 }` (1-5)

**Ответ (200):**

```json
{
  "average_rating": 4.3,
  "ratings_count": 12
}
```

### GET /api/v1/notebooks/:id/rating

**Ответ (200):**

```json
{
  "average_rating": 4.3,
  "ratings_count": 12
}
```

---

## Публичный каталог (Community) 🆕

> ⚠️ В планах. Сейчас фронт работает напрямую через Supabase SDK.

### GET /api/v1/notebooks/community

Без авторизации.

**Параметры:**

| Параметр | Тип  | По умолчанию | Описание                                                 |
| ---------------- | ------- | ----------------------- | ---------------------------------------------------------------- |
| `search`       | string  | —                      | Поиск по названию, описанию и тегам |
| `tags`         | string  | —                      | Теги через запятую                               |
| `sort`         | string  | `rating`              | `rating`, `newest`, `popular`                              |
| `page`         | integer | 1                       | Страница                                                 |
| `limit`        | integer | 20                      | На странице (макс. 50)                             |

**Ответ (200):**

```json
{
  "notebooks": [
    {
      "id": "uuid",
      "title": "Тригонометрия для ЕГЭ",
      "description": "Конспект по тригонометрии",
      "color": "#A78BFA",
      "tags": ["math", "EGE", "тригонометрия"],
      "average_rating": 4.5,
      "ratings_count": 28,
      "pages_count": 15,
      "author": { "id": "uuid", "first_name": "Илья", "last_name": "Емельянов", "email": "..." },
      "created_at": "..."
    }
  ],
  "total": 142,
  "page": 1,
  "limit": 20
}
```

---

## Профиль (Users) 🆕

### PUT /api/v1/users/me/pinned-notebook

**Тело:** `{ "notebook_id": "uuid" }`

**Ответ:** `{ "message": "тетрадь закреплена" }`

### DELETE /api/v1/users/me/pinned-notebook

**Ответ:** `{ "message": "тетрадь откреплена" }`

---

## Ошибки

| Код  | Описание                  |
| ------- | --------------------------------- |
| `400` | Неверный запрос     |
| `401` | Не авторизован       |
| `403` | Нет доступа             |
| `404` | Не найдено               |
| `500` | Внутренняя ошибка |

Формат: `{ "error": "описание ошибки" }`

---
