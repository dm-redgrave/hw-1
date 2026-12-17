# ДЗ 2. Землетрясения USGS

В ДЗ 1 события загружались в PostgreSQL из Jupyter. Теперь загрузкой управляет Airflow, а dbt строит историю магнитуды.

Источник - два ответа USGS Earthquake Catalog в формате GeoJSON из `sample_data`. В них 126 землетрясений магнитудой от 4,5 за первую неделю января 2026 года.

## Схема данных

```text
GeoJSON -> stg.earthquake_batches -> проверка качества -> ods.earthquakes
Обработанные пакеты STG -> ods.magnitude_revisions -> ods.magnitude_history
```

| Объект | Одна строка | Ключ | Остальные поля |
| --- | --- | --- | --- |
| `stg.earthquake_batches` | Исходный пакет | `batch_id text` | `payload jsonb`<br>`loaded_at timestamptz`<br>`processed_at timestamptz` |
| `ods.earthquakes` | Текущее состояние события | `event_id text` | `occurred_at timestamptz`<br>`updated_at timestamptz`<br>`place text`<br>`batch_id text`<br>`magnitude double precision`<br>`longitude double precision`<br>`latitude double precision`<br>`depth_km double precision` |
| `ods.magnitude_revisions` | Редакция события | `event_id text`<br>`updated_at timestamptz` | `magnitude double precision`<br>`batch_id text` |
| `ods.magnitude_history` | Версия магнитуды | `event_id text`<br>`valid_from timestamptz` | `magnitude double precision`<br>`batch_id text`<br>`valid_to timestamptz`<br>`is_current boolean` |

## Загрузка и проверки

1. `extract_to_stg` сохраняет каждый пакет в STG один раз по `batch_id`.
2. `check_quality` проверяет заполненность и уникальность `event_id` в пакете, долготу от -180 до 180 градусов, широту от -90 до 90 градусов и магнитуду от 4,5. При ошибке загрузка останавливается.
3. `load_ods` инкрементально загружает пакет с `processed_at IS NULL` и отмечает время обработки в той же транзакции. Новые события добавляются, существующие обновляются по `event_id` при более позднем `properties.updated`.
4. `build_history` запускает `dbt build`. Представление `magnitude_revisions` читает обработанные пакеты STG через `source`. Модель `magnitude_history` использует это представление через `ref` и пересчитывает историю с учётом запоздавших изменений.

При изменении магнитуды время `properties.updated` задаёт `valid_to` прежней версии и `valid_from` новой (SCD2). dbt проверяет, что интервалы не пересекаются и единственная версия с `is_current = true` совпадает с ODS.

События не удаляются, так как пакеты содержат лишь часть каталога без признака удаления.

## Запуск

Выполнить в PowerShell из корня репозитория при запущенном Docker.

```powershell
Set-Location hw_2
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
docker compose up -d --build --wait
```

Войти в Airflow на порту `18080` с логином `AIRFLOW_ADMIN_USER` и паролем `AIRFLOW_ADMIN_PASSWORD` из `.env`. Включить DAG `earthquakes`. Через Trigger DAG запускать пакеты по порядку, указывая `batch_id` и дожидаясь завершения каждого запуска.

## Результаты запуска на чистой базе

1. `batch_001` - в ODS 56 строк, все `event_id` уникальны.
2. `batch_002` - запустить дважды. Первый запуск добавил 70 событий, повторный - 0. После каждого запуска в ODS 126 строк и 126 уникальных `event_id`.
3. `batch_999` - для проверки задана широта 91 градус. Задача `check_quality` получила статус `failed`. В ODS осталось 126 строк.
4. `batch_003` - запустить дважды. При тестовом изменении магнитуды события `us7000rrd6` версия 4,5 закрылась, а 4,7 стала текущей. В истории 127 версий, из них 126 актуальных. Повтор новых версий не создал.

## Проверка результата

```powershell
@'
SELECT batch_id, jsonb_array_length(payload->'features') AS events, processed_at
FROM stg.earthquake_batches ORDER BY batch_id;

SELECT count(*) AS total_rows, count(DISTINCT event_id) AS unique_ids
FROM ods.earthquakes;

SELECT * FROM ods.magnitude_revisions
WHERE event_id = 'us7000rrd6' ORDER BY updated_at;

SELECT * FROM ods.magnitude_history
WHERE event_id = 'us7000rrd6' ORDER BY valid_from;
'@ | docker compose exec -T postgres psql -U etl_user -d earthquakes
```
