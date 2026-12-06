\set ON_ERROR_STOP on
\pset pager off
\echo === Connection ===
SELECT current_user, current_database();
SELECT 1 / CASE WHEN current_user = 'team39' AND current_database() = 'idp' THEN 1 ELSE 0 END AS identity_ok;

\echo === External table ===
CREATE EXTERNAL TABLE team39.team39_ext (
    pickup_day DATE,
    pickup_zone_id INTEGER,
    passenger_count NUMERIC,
    trip_distance NUMERIC,
    amount_cents BIGINT,
    vendor_id INTEGER,
    pickup_at TIMESTAMP,
    dropoff_at TIMESTAMP
)
LOCATION ('gpfdist://team-05-en:8081/team39/taxi_small_hw6.csv')
FORMAT 'CSV' (HEADER DELIMITER ',')
ENCODING 'UTF8';

SELECT COUNT(*) AS external_rows,
       1 / CASE WHEN COUNT(*) = 100000 THEN 1 ELSE 0 END AS count_ok
FROM team39.team39_ext;
SELECT * FROM team39.team39_ext LIMIT 5;

\echo === Distributed table and load ===
CREATE TABLE team39.team39_taxi (
    pickup_day DATE,
    pickup_zone_id INTEGER,
    passenger_count NUMERIC,
    trip_distance NUMERIC,
    amount_cents BIGINT,
    vendor_id INTEGER,
    pickup_at TIMESTAMP,
    dropoff_at TIMESTAMP
)
DISTRIBUTED BY (pickup_at);

INSERT INTO team39.team39_taxi
SELECT * FROM team39.team39_ext;

SELECT COUNT(*) AS internal_rows,
       1 / CASE WHEN COUNT(*) = 100000 THEN 1 ELSE 0 END AS count_ok
FROM team39.team39_taxi;

\echo === Distribution ===
SELECT gp_segment_id, COUNT(*) AS row_count
FROM team39.team39_taxi
GROUP BY gp_segment_id ORDER BY gp_segment_id;

\echo === Analytics: boroughs ===
SELECT z.borough, COUNT(*) AS trips,
       ROUND(SUM(t.amount_cents) / 100.0, 2) AS revenue_usd,
       ROUND(AVG(t.trip_distance), 2) AS avg_distance,
       ROUND(AVG(t.amount_cents) / 100.0, 2) AS avg_trip_cost_usd
FROM team39.team39_taxi AS t
JOIN public.taxi_zones AS z ON t.pickup_zone_id = z.location_id
GROUP BY z.borough
ORDER BY revenue_usd DESC;

\echo === Analytics: hours ===
SELECT EXTRACT(HOUR FROM pickup_at)::INTEGER AS pickup_hour,
       COUNT(*) AS trips,
       ROUND(SUM(amount_cents) / 100.0, 2) AS revenue_usd,
       ROUND(AVG(amount_cents) / 100.0, 2) AS avg_trip_cost_usd
FROM team39.team39_taxi GROUP BY 1 ORDER BY trips DESC;

\echo === Daily aggregate ===
CREATE TABLE team39.team39_daily AS
SELECT pickup_day, COUNT(*) AS trips,
       ROUND(SUM(amount_cents) / 100.0, 2) AS revenue_usd,
       ROUND(AVG(trip_distance), 2) AS avg_distance
FROM team39.team39_taxi
GROUP BY pickup_day
DISTRIBUTED BY (pickup_day);

SELECT * FROM team39.team39_daily ORDER BY pickup_day;
SELECT SUM(trips) AS daily_rows,
       1 / CASE WHEN SUM(trips) = 100000 THEN 1 ELSE 0 END AS count_ok
FROM team39.team39_daily;

\echo === Statistics and external table cleanup ===
ANALYZE team39.team39_taxi;
ANALYZE team39.team39_daily;
DROP EXTERNAL TABLE team39.team39_ext;
