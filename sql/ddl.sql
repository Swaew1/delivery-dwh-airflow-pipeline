-- ==========================================
-- STG Layer: сырые данные из Delivery REST API
-- ==========================================
CREATE SCHEMA IF NOT EXISTS stg;

CREATE TABLE IF NOT EXISTS stg.api_couriers (
    id SERIAL PRIMARY KEY,
    courier_id VARCHAR NOT NULL UNIQUE,
    object_value JSONB NOT NULL,
    update_ts TIMESTAMP NOT NULL
);

CREATE TABLE IF NOT EXISTS stg.api_deliveries (
    id SERIAL PRIMARY KEY,
    order_id VARCHAR NOT NULL UNIQUE,
    delivery_id VARCHAR NOT NULL,
    courier_id VARCHAR,
    object_value JSONB NOT NULL,
    delivery_ts TIMESTAMP NOT NULL,
    update_ts TIMESTAMP NOT NULL
);

-- ==========================================
-- DDS Layer: справочник курьеров и факты доставок
-- ==========================================
CREATE SCHEMA IF NOT EXISTS dds;

CREATE TABLE IF NOT EXISTS dds.dm_couriers (
    id SERIAL PRIMARY KEY,
    courier_id VARCHAR NOT NULL UNIQUE,
    courier_name VARCHAR NOT NULL
);

CREATE TABLE IF NOT EXISTS dds.fct_deliveries (
    id SERIAL PRIMARY KEY,
    order_id INT NOT NULL UNIQUE REFERENCES dds.dm_orders (id),
    courier_id INT NOT NULL REFERENCES dds.dm_couriers (id),
    timestamp_id INT NOT NULL REFERENCES dds.dm_timestamps (id),
    delivery_ts TIMESTAMP NOT NULL,
    rate SMALLINT NOT NULL CHECK (rate >= 1 AND rate <= 5),
    tip_sum NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (tip_sum >= 0)
);

-- ==========================================
-- CDM Layer: витрина расчётов с курьерами
-- ==========================================
CREATE SCHEMA IF NOT EXISTS cdm;

CREATE TABLE IF NOT EXISTS cdm.dm_courier_ledger (
    id SERIAL PRIMARY KEY,
    courier_id VARCHAR NOT NULL,
    courier_name VARCHAR NOT NULL,
    settlement_year SMALLINT NOT NULL CHECK (settlement_year >= 2020 AND settlement_year < 2500),
    settlement_month SMALLINT NOT NULL CHECK (settlement_month >= 1 AND settlement_month <= 12),
    orders_count INT NOT NULL DEFAULT 0 CHECK (orders_count >= 0),
    orders_total_sum NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (orders_total_sum >= 0),
    rate_avg NUMERIC(3, 2) NOT NULL DEFAULT 0 CHECK (rate_avg >= 0 AND rate_avg <= 5),
    order_processing_fee NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (order_processing_fee >= 0),
    courier_order_sum NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (courier_order_sum >= 0),
    courier_tips_sum NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (courier_tips_sum >= 0),
    courier_reward_sum NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (courier_reward_sum >= 0),
    CONSTRAINT dm_courier_ledger_unique UNIQUE (courier_id, settlement_year, settlement_month)
);
