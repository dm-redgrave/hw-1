# ДЗ 1. Землетрясения USGS

## Источник данных

USGS Earthquake Catalog - публичный REST API с данными о землетрясениях в GeoJSON. API выбран за поддержку фильтров и пагинации без ключа. Выборка содержит 126 событий магнитудой от 4,5 за первую неделю января 2026 года (UTC). [Эндпоинт выборки](https://earthquake.usgs.gov/fdsnws/event/1/query?format=geojson&starttime=2026-01-01&endtime=2026-01-08&minmagnitude=4.5&eventtype=earthquake)

Пример записи из `features`:

```json
{
  "id": "us7000rrd6",
  "properties": {
    "time": 1767230720926,
    "mag": 4.5,
    "place": "South Sandwich Islands region"
  },
  "geometry": {
    "type": "Point",
    "coordinates": [-28.1811, -56.177, 118.207]
  }
}
```

## Целевая таблица `stg.earthquakes`

| Поле USGS | Тип в JSON | Столбец PostgreSQL | Тип PostgreSQL | Значение |
| --- | --- | --- | --- | --- |
| `id` | `string` | `event_id` | `TEXT PRIMARY KEY` | Идентификатор события |
| `properties.time` | `number` (integer) | `occurred_at` | `TIMESTAMPTZ` | Время события в миллисекундах Unix, преобразуется в дату и время UTC |
| `properties.mag` | `number` | `magnitude` | `DOUBLE PRECISION` | Магнитуда |
| `properties.place` | `string` / `null` | `place` | `TEXT NULL` | Место события |
| `geometry.coordinates[0]` | `number` | `longitude` | `DOUBLE PRECISION` | Долгота, градусы |
| `geometry.coordinates[1]` | `number` | `latitude` | `DOUBLE PRECISION` | Широта, градусы |
| `geometry.coordinates[2]` | `number` | `depth_km` | `DOUBLE PRECISION` | Глубина, км |

## Архитектура

```text
USGS REST API -> notebooks/etl.ipynb -> PostgreSQL (stg.earthquakes)
```

## Запуск в PowerShell

Запустить Docker Desktop.

```powershell
git clone 'https://github.com/dm-redgrave/hw-1.git' hw-1
Set-Location -LiteralPath 'hw-1'
if (-not (Test-Path -LiteralPath '.env')) {
    Copy-Item -LiteralPath '.env.example' -Destination '.env'
}
docker compose up -d --wait
py -3.14 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

В VS Code с расширениями Python и Jupyter открыть `notebooks/etl.ipynb`, выбрать ядро `.venv` и нажать **Run All**. Проверить число строк:

```powershell
docker compose exec -T postgres psql -U etl_user -d earthquakes -c 'SELECT COUNT(*) FROM stg.earthquakes'
```

## Результат

![Количество строк и первые пять записей в PostgreSQL](docs/etl-result.png)

## Что можно улучшить

- Повторять запросы при временных ошибках API, увеличивая паузу между попытками.
- Загружать только события, обновлённые после предыдущего запуска, используя параметр USGS `updatedafter`.
