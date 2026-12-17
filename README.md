# Delivery Service DWH (PostgreSQL & Apache Airflow)

Трёхслойное аналитическое хранилище данных (**STG → DDS → CDM**) для сервиса доставки еды на базе **PostgreSQL** и **Apache Airflow**. Пайплайн собирает данные из REST API службы доставки и OLTP-базы бонусной системы, нормализует их и строит финансовые витрины расчётов с курьерами и ресторанами.

## Бизнес-задача
Автоматизировать ежемесячный расчёт выплат курьерам (`cdm.dm_courier_ledger`) и ежедневные расчёты с ресторанами (`cdm.dm_settlement_report`) с учётом рейтингов, минимальных гарантий за заказ, чаевых и комиссий платформы.

## Архитектура пайплайна

```mermaid
flowchart LR
    subgraph Sources[Источники данных]
        API[Delivery REST API<br/>/couriers, /deliveries]
        OLTP[(PostgreSQL OLTP<br/>Bonus System)]
    end

    subgraph DWH[PostgreSQL DWH]
        STG[(STG Layer<br/>api_couriers, api_deliveries,<br/>bonussystem_*)]
        DDS[(DDS Layer<br/>dm_couriers, fct_deliveries,<br/>dm_orders, fct_product_sales)]
        CDM1[(CDM Mart<br/>dm_courier_ledger)]
        CDM2[(CDM Mart<br/>dm_settlement_report)]
    end

    API -->|Pagination + 7d window| STG
    OLTP -->|Watermark / Outbox| STG
    STG -->|JSON Parse + Upsert| DDS
    DDS -->|Aggregation + Rate Rules| CDM1
    DDS -->|Aggregation| CDM2
```

## Стек технологий
* **Хранилище данных:** PostgreSQL (слои `stg`, `dds`, `cdm`)
* **Оркестрация:** Apache Airflow (`PostgresHook`, `PythonOperator`, `Variables`)
* **Интеграции и языки:** Python (`requests`, `psycopg2`), SQL

## Ключевые инженерные решения
* **Инкрементальная загрузка (Watermark):** события из `public.outbox` бонусной системы загружаются инкрементально с сохранением курсора (`last_id`) в таблице `stg.srv_wf_settings` в единой транзакции с записью данных.
* **Работа с REST API:** выгрузка курьеров и доставок реализована с постраничной пагинацией (`limit/offset`) и скользящим окном за последние 7 дней для захвата поздних обновлений.
* **Идемпотентность:** все загрузки в слои `stg`, `dds` и `cdm` используют `ON CONFLICT ... DO UPDATE / DO NOTHING`, что гарантирует отсутствие дублей при повторных запусках DAG-ов.
* **Сложная бизнес-логика в SQL:** расчёт выплат курьерам учитывает прогрессивную ставку в зависимости от рейтинга, минимальную гарантированную оплату за заказ (`GREATEST`) и комиссию с чаевых.

## Структура репозитория
```text
├── src/
│   └── dags/
│       ├── lib/                        # Утилиты подключения к PostgreSQL и MongoDB
│       ├── stg_bonus_system_dag.py     # Загрузка рангов, пользователей и outbox-событий (инкрементально)
│       ├── stg_courier_api_dag.py      # Выгрузка курьеров и доставок из REST API + загрузка фактов в DDS
│       ├── dds_couriers_dag.py         # Наполнение справочника dds.dm_couriers
│       ├── cdm_courier_ledger_dag.py   # Расчёт витрины выплат курьерам (cdm.dm_courier_ledger)
│       └── cdm_settlement_report_dag.py# Расчёт витрины расчётов с ресторанами (cdm.dm_settlement_report)
├── sql/
│   └── ddl.sql                         # DDL-скрипты таблиц слоёв STG, DDS и CDM
├── .gitignore
├── requirements.txt
└── README.md
```

## Настройка и запуск
1. Установите зависимости:
   ```bash
   pip install -r requirements.txt
   ```
2. Настройте в **Apache Airflow**:
   * **Connections:** `PG_WAREHOUSE_CONNECTION` (DWH), `PG_ORIGIN_BONUS_SYSTEM_CONNECTION` (OLTP-источник)
   * **Variables:** `COURIER_API_URL`, `COURIER_API_NICKNAME`, `COURIER_API_COHORT`, `COURIER_API_KEY`
3. Запустите DAG-и в порядке слоёв: `stg_*` → `dds_*` → `cdm_*`.
