/* =============================================================================
   PROJECT : Customer Call Logs – Churn Prediction
   PHASE   : 1b — KPI Views (Reusable Analytics Layer)
   TABLE   : call_logs_final  (read-only — views only, no data changes)
   PURPOSE : Create persistent views for dashboards and downstream churn features
   SECTIONS:
       V01  Overall KPI summary
       V02  Daily call volume
       V03  Weekly trend
       V04  Top products by call volume
       V05  Agent workload & contribution
       V06  Department workload split
       V07  Form category issue distribution
       V08  Top 5 form names (workload concentration)
       V09  Logging compliance by form category
       V10  SEE subject analysis
       V11  Ticket status distribution
       V12  Per-product churn signals (feeds feature engineering)
   =============================================================================*/

USE customer_call_logs_churn;


-- =============================================================================
-- V01  OVERALL KPI SUMMARY
-- =============================================================================
DROP VIEW IF EXISTS vw_kpi_summary;
CREATE VIEW vw_kpi_summary AS
SELECT
    COUNT(call_id)                                                          AS total_calls,
    COUNT(DISTINCT agent_name)                                              AS total_agents,
    COUNT(DISTINCT agent_department)                                        AS total_departments,
    COUNT(DISTINCT product_id)                                              AS total_products,
    COUNT(DISTINCT form_name)                                               AS total_form_types,
    COUNT(DISTINCT form_category)                                           AS total_form_categories,

    SUM(CASE WHEN log_status = 'logged'   THEN 1 ELSE 0 END)               AS logged_calls,
    SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END)               AS unlogged_calls,
    ROUND(
        SUM(CASE WHEN log_status = 'logged' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                                                       AS logging_rate_pct,

    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END)                AS incoming_calls,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END)                AS outgoing_calls,
    ROUND(
        SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                                                       AS incoming_pct,

    MIN(DATE(call_timestamp))                                               AS data_start,
    MAX(DATE(call_timestamp))                                               AS data_end
FROM call_logs_final;

SELECT * FROM vw_kpi_summary;


-- =============================================================================
-- V02  DAILY CALL VOLUME
-- =============================================================================
DROP VIEW IF EXISTS vw_daily_volume;
CREATE VIEW vw_daily_volume AS
SELECT
    DATE(call_timestamp)                                                    AS call_date,
    COUNT(*)                                                                AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END)                AS incoming,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END)                AS outgoing,
    ROUND(
        SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                                                       AS incoming_pct
FROM call_logs_final
GROUP BY DATE(call_timestamp)
ORDER BY call_date;

SELECT * FROM vw_daily_volume;


-- =============================================================================
-- V03  WEEKLY TREND
-- =============================================================================
DROP VIEW IF EXISTS vw_weekly_trend;
CREATE VIEW vw_weekly_trend AS
SELECT
    CASE
        WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-22' THEN 'Week 1'
        WHEN DATE(call_timestamp) BETWEEN '2025-12-23' AND '2025-12-29' THEN 'Week 2'
        WHEN DATE(call_timestamp) BETWEEN '2025-12-30' AND '2026-01-05' THEN 'Week 3'
        WHEN DATE(call_timestamp) BETWEEN '2026-01-06' AND '2026-01-14' THEN 'Week 4'
    END                                                                     AS week_label,
    COUNT(*)                                                                AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END)                AS incoming,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END)                AS outgoing
FROM call_logs_final
GROUP BY week_label
ORDER BY MIN(DATE(call_timestamp));

SELECT * FROM vw_weekly_trend;


-- =============================================================================
-- V04  TOP PRODUCTS BY CALL VOLUME
-- =============================================================================
DROP VIEW IF EXISTS vw_top_products;
CREATE VIEW vw_top_products AS
SELECT
    product_id,
    product_name,
    COUNT(*)                                                                AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END)                AS incoming_calls,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END)                AS outgoing_calls,
    ROUND(
        SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                                                       AS incoming_pct,
    MIN(DATE(call_timestamp))                                               AS first_call,
    MAX(DATE(call_timestamp))                                               AS last_call
FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name
ORDER BY total_calls DESC;

SELECT * FROM vw_top_products LIMIT 10;


-- =============================================================================
-- V05  AGENT WORKLOAD
-- =============================================================================
DROP VIEW IF EXISTS vw_agent_workload;
CREATE VIEW vw_agent_workload AS
SELECT
    agent_name,
    agent_department,
    COUNT(*)                                                                AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END)                AS incoming,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END)                AS outgoing,
    SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END)               AS unlogged,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)                      AS pct_of_total
FROM call_logs_final
GROUP BY agent_name, agent_department
ORDER BY total_calls DESC;

SELECT * FROM vw_agent_workload LIMIT 15;

-- Concentration check: top 7 vs rest
SELECT
    CASE WHEN rnk <= 7 THEN 'Top 7 Agents' ELSE 'Other Agents' END         AS agent_group,
    SUM(total_calls)                                                         AS calls,
    ROUND(SUM(total_calls) * 100.0 / (SELECT COUNT(*) FROM call_logs_final), 2) AS pct
FROM (
    SELECT agent_name, COUNT(*) AS total_calls,
           DENSE_RANK() OVER (ORDER BY COUNT(*) DESC) AS rnk
    FROM call_logs_final
    GROUP BY agent_name
) ranked
GROUP BY agent_group;


-- =============================================================================
-- V06  DEPARTMENT WORKLOAD SPLIT
-- =============================================================================
DROP VIEW IF EXISTS vw_department_workload;
CREATE VIEW vw_department_workload AS
SELECT
    agent_department,
    COUNT(*)                                                                AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END)                AS incoming,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END)                AS outgoing,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)                      AS pct_share,
    ROUND(
        SUM(CASE WHEN log_status = 'logged' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                                                       AS compliance_pct
FROM call_logs_final
GROUP BY agent_department
ORDER BY total_calls DESC;

SELECT * FROM vw_department_workload;


-- =============================================================================
-- V07  FORM CATEGORY ISSUE DISTRIBUTION
-- =============================================================================
DROP VIEW IF EXISTS vw_form_category_issues;
CREATE VIEW vw_form_category_issues AS
SELECT
    form_category,
    COUNT(*)                                                                AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)                      AS pct_share
FROM call_logs_final
GROUP BY form_category
ORDER BY total_calls DESC;

SELECT * FROM vw_form_category_issues;


-- =============================================================================
-- V08  TOP 5 FORM NAMES — WORKLOAD CONCENTRATION
-- =============================================================================
DROP VIEW IF EXISTS vw_workload_concentration;
CREATE VIEW vw_workload_concentration AS
WITH top5 AS (
    SELECT form_name, COUNT(*) AS vol
    FROM call_logs_final
    WHERE form_name NOT IN ('Unlogged_No_Data', 'Missing_Logged_Data')
    GROUP BY form_name
    ORDER BY vol DESC
    LIMIT 5
)
SELECT
    CASE WHEN t.form_name IS NOT NULL THEN 'Top 5 Forms' ELSE 'Other Forms' END AS form_group,
    SUM(f.vol_all)                                                               AS total_calls,
    ROUND(SUM(f.vol_all) * 100.0 / (SELECT COUNT(*) FROM call_logs_final), 2)   AS pct_share
FROM (
    SELECT form_name, COUNT(*) AS vol_all
    FROM call_logs_final
    GROUP BY form_name
) f
LEFT JOIN top5 t ON f.form_name = t.form_name
GROUP BY form_group;

SELECT * FROM vw_workload_concentration;


-- =============================================================================
-- V09  LOGGING COMPLIANCE BY FORM CATEGORY
-- =============================================================================
DROP VIEW IF EXISTS vw_compliance_by_category;
CREATE VIEW vw_compliance_by_category AS
SELECT
    form_category,
    COUNT(*)                                                                AS total_calls,
    SUM(CASE WHEN log_status = 'logged'   THEN 1 ELSE 0 END)               AS logged,
    SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END)               AS unlogged,
    ROUND(
        SUM(CASE WHEN log_status = 'logged' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                                                       AS compliance_pct
FROM call_logs_final
GROUP BY form_category
ORDER BY total_calls DESC;

SELECT * FROM vw_compliance_by_category;


-- =============================================================================
-- V10  SEE SUBJECT ANALYSIS (Nepali vs English medium)
-- =============================================================================
DROP VIEW IF EXISTS vw_see_subject_analysis;
CREATE VIEW vw_see_subject_analysis AS
SELECT
    CASE
        WHEN product_name LIKE '%English%' THEN 'English Medium'
        ELSE 'Nepali Medium'
    END                                                                     AS medium,
    COUNT(*)                                                                AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)                      AS pct_share
FROM call_logs_final
WHERE product_name LIKE 'SEE%'
  AND product_name NOT IN ('Missing Product Name')
GROUP BY medium
ORDER BY total_calls DESC;

-- SEE vs other department traffic
DROP VIEW IF EXISTS vw_see_vs_other;
CREATE VIEW vw_see_vs_other AS
SELECT
    CASE
        WHEN product_name LIKE 'SEE%' THEN 'SEE Products'
        ELSE 'Non-SEE Products'
    END                                                                     AS product_group,
    COUNT(*)                                                                AS total_calls
FROM call_logs_final
WHERE agent_department LIKE 'SEE%'
GROUP BY product_group;

SELECT * FROM vw_see_subject_analysis;
SELECT * FROM vw_see_vs_other;


-- =============================================================================
-- V11  TICKET STATUS DISTRIBUTION
-- =============================================================================
DROP VIEW IF EXISTS vw_ticket_status;
CREATE VIEW vw_ticket_status AS
SELECT
    ticket_status,
    COUNT(*)                                                                AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)                      AS pct_share
FROM call_logs_final
GROUP BY ticket_status
ORDER BY total_calls DESC;

SELECT * FROM vw_ticket_status;


-- =============================================================================
-- V12  PER-PRODUCT CHURN SIGNALS
--      This view feeds directly into Phase 2 (feature engineering)
--      Each row = one product with all behavioral signals pre-computed
-- =============================================================================
DROP VIEW IF EXISTS vw_product_churn_signals;
CREATE VIEW vw_product_churn_signals AS
SELECT
    product_id,
    product_name,

    -- Volume
    COUNT(*)                                                                AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END)                AS incoming_calls,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END)                AS outgoing_calls,
    ROUND(
        SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) * 100.0
        / NULLIF(COUNT(*), 0), 2
    )                                                                       AS incoming_pct,

    -- Recency
    MIN(DATE(call_timestamp))                                               AS first_call_date,
    MAX(DATE(call_timestamp))                                               AS last_call_date,
    DATEDIFF(MAX(DATE(call_timestamp)), MIN(DATE(call_timestamp)))          AS active_day_span,
    DATEDIFF('2026-01-14', MAX(DATE(call_timestamp)))                       AS days_since_last_call,

    -- Weekly breakdown
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-22' THEN 1 ELSE 0 END) AS week1_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-23' AND '2025-12-29' THEN 1 ELSE 0 END) AS week2_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-30' AND '2026-01-05' THEN 1 ELSE 0 END) AS week3_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-06' AND '2026-01-14' THEN 1 ELSE 0 END) AS week4_calls,

    -- Half-period split
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END) AS first_half_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-01' AND '2026-01-14' THEN 1 ELSE 0 END) AS second_half_calls,

    -- Volume change %
    ROUND(
        (SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-01' AND '2026-01-14' THEN 1 ELSE 0 END)
        - SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END))
        * 100.0
        / NULLIF(SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END), 0),
        2
    )                                                                       AS half_period_change_pct,

    -- Engagement quality
    ROUND(
        SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END) * 100.0 / NULLIF(COUNT(*), 0),
        2
    )                                                                       AS unlogged_pct,

    -- Churn label (Composite Rule C: silent in week 4 OR >50% volume drop)
    CASE
        WHEN SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-06' AND '2026-01-14' THEN 1 ELSE 0 END) = 0
          OR (
                SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-01' AND '2026-01-14' THEN 1 ELSE 0 END)
                < SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END) * 0.5
             )
        THEN 1
        ELSE 0
    END                                                                     AS churned

FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name;

-- Quick churn summary
SELECT
    churned,
    COUNT(*)                         AS product_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 1) AS pct
FROM vw_product_churn_signals
GROUP BY churned;

-- Full signal table (use this as input for Phase 2 feature engineering)
SELECT * FROM vw_product_churn_signals ORDER BY churned DESC, total_calls DESC;


-- =============================================================================
-- LIST ALL VIEWS CREATED
-- =============================================================================
SELECT TABLE_NAME AS view_name
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = 'customer_calls'
ORDER BY TABLE_NAME;


-- =============================================================================
-- END OF PHASE 1b — KPI VIEWS
-- =============================================================================
