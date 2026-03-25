/* =============================================================================
   PROJECT : Customer Call Logs – Churn Prediction
   PHASE   : 1 — Exploratory Data Analysis (EDA) & Profiling
   TABLE   : call_logs_final  (read-only for this phase — no modifications)
   PURPOSE : Understand distributions, trends, and patterns before feature engineering
   SECTIONS:
       1.1  Dataset overview
       1.2  Call volume & type distribution
       1.3  Temporal trends (daily, hourly, weekly)
       1.4  Agent & department profiling
       1.5  Product & category hierarchy
       1.6  Form & ticket analysis
       1.7  Logging compliance audit
       1.8  Customer engagement signals
       1.9  Data completeness scorecard
   =============================================================================*/

USE customer_call_logs_churn;


-- =============================================================================
-- SECTION 1.1  DATASET OVERVIEW
-- =============================================================================

-- Row & column count
SELECT COUNT(*)               AS total_records   FROM call_logs_final;
SELECT COUNT(DISTINCT call_id) AS unique_calls    FROM call_logs_final;

-- Date range of cleaned data
SELECT
    MIN(DATE(call_timestamp)) AS data_start_date,
    MAX(DATE(call_timestamp)) AS data_end_date,
    DATEDIFF(
        MAX(DATE(call_timestamp)),
        MIN(DATE(call_timestamp))
    ) + 1                                         AS total_days_covered
FROM call_logs_final;

-- Distinct entity counts
SELECT
    COUNT(DISTINCT agent_name)        AS unique_agents,
    COUNT(DISTINCT agent_department)  AS unique_departments,
    COUNT(DISTINCT product_id)        AS unique_products,
    COUNT(DISTINCT product_name)      AS unique_product_names,
    COUNT(DISTINCT form_name)         AS unique_form_types,
    COUNT(DISTINCT form_category)     AS unique_form_categories,
    COUNT(DISTINCT category)          AS unique_issue_categories,
    COUNT(DISTINCT ticket_status)     AS unique_ticket_statuses
FROM call_logs_final;


-- =============================================================================
-- SECTION 1.2  CALL VOLUME & TYPE DISTRIBUTION
-- =============================================================================

-- Call type split (Incoming vs Outgoing)
SELECT
    call_type,
    COUNT(*)                                                      AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)            AS pct_of_total
FROM call_logs_final
GROUP BY call_type
ORDER BY total_calls DESC;

-- Log status split
SELECT
    log_status,
    COUNT(*)                                                      AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)            AS pct_of_total
FROM call_logs_final
GROUP BY log_status
ORDER BY total_calls DESC;

-- Call status distribution (should only be 'Answered' in this dataset)
SELECT
    call_status,
    COUNT(*) AS total_calls
FROM call_logs_final
GROUP BY call_status;

-- Call type × log status cross-tab
SELECT
    call_type,
    log_status,
    COUNT(*) AS total_calls
FROM call_logs_final
GROUP BY call_type, log_status
ORDER BY call_type, log_status;


-- =============================================================================
-- SECTION 1.3  TEMPORAL TRENDS
-- =============================================================================

-- 1.3a  Daily call volume
SELECT
    DATE(call_timestamp)              AS call_date,
    COUNT(*)                          AS daily_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) AS incoming_calls,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END) AS outgoing_calls
FROM call_logs_final
GROUP BY DATE(call_timestamp)
ORDER BY call_date;

-- 1.3b  Weekly volume (to spot trends across the 4-week period)
SELECT
    CASE
        WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-22' THEN 'Week 1 (Dec 16 - 22)'
        WHEN DATE(call_timestamp) BETWEEN '2025-12-23' AND '2025-12-29' THEN 'Week 2 (Dec 23 - 29)'
        WHEN DATE(call_timestamp) BETWEEN '2025-12-30' AND '2026-01-05' THEN 'Week 3 (Dec 30 - Jan 5)'
        WHEN DATE(call_timestamp) BETWEEN '2026-01-06' AND '2026-01-14' THEN 'Week 4 (Jan 6- 14)'
    END                               AS week_label,
    COUNT(*)                          AS weekly_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) AS incoming,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END) AS outgoing,
    ROUND(
        SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                 AS incoming_pct
FROM call_logs_final
GROUP BY week_label
ORDER BY MIN(DATE(call_timestamp));

-- 1.3c  Hourly call volume (to find peak hours)
SELECT
    HOUR(call_timestamp)              AS call_hour,
    COUNT(*)                          AS hourly_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct_of_day
FROM call_logs_final
GROUP BY call_hour
ORDER BY call_hour;

-- 1.3d  Day-of-week pattern (Mon=2, Sun=1 in MySQL DAYOFWEEK)
SELECT
    DAYNAME(call_timestamp)           AS day_of_week,
    DAYOFWEEK(call_timestamp)         AS dow_num,
    COUNT(*)                          AS total_calls
FROM call_logs_final
GROUP BY day_of_week, dow_num
ORDER BY dow_num;


-- =============================================================================
-- SECTION 1.4  AGENT & DEPARTMENT PROFILING
-- =============================================================================

-- 1.4a  Department volume
SELECT
    agent_department,
    COUNT(*)                          AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct_share
FROM call_logs_final
GROUP BY agent_department
ORDER BY total_calls DESC;

-- 1.4b  Top 15 agents by call volume
SELECT
    agent_name,
    agent_department,
    COUNT(*)                          AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) AS incoming,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END) AS outgoing,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2)       AS pct_of_total
FROM call_logs_final
GROUP BY agent_name, agent_department
ORDER BY total_calls DESC
LIMIT 15;

-- 1.4c  Top 7 agents vs rest (workload concentration)
WITH agent_totals AS (
    SELECT agent_name, COUNT(*) AS total_calls
    FROM call_logs_final
    GROUP BY agent_name
),
ranked AS (
    SELECT *, DENSE_RANK() OVER (ORDER BY total_calls DESC) AS rnk
    FROM agent_totals
)
SELECT
    CASE WHEN rnk <= 7 THEN 'Top 7 Agents' ELSE 'Other Agents' END AS agent_group,
    SUM(total_calls)  AS total_calls,
    ROUND(SUM(total_calls) * 100.0 / (SELECT COUNT(*) FROM call_logs_final), 2) AS pct_share
FROM ranked
GROUP BY agent_group;

-- 1.4d  Logging compliance rate by department
SELECT
    agent_department,
    COUNT(*)                                                          AS total_calls,
    SUM(CASE WHEN log_status = 'logged'   THEN 1 ELSE 0 END)         AS logged,
    SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END)         AS unlogged,
    ROUND(
        SUM(CASE WHEN log_status = 'logged' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                                                  AS compliance_rate_pct
FROM call_logs_final
GROUP BY agent_department
ORDER BY total_calls DESC;


-- =============================================================================
-- SECTION 1.5  PRODUCT & CATEGORY HIERARCHY
-- =============================================================================

-- 1.5a  Top 20 products by call volume
SELECT
    product_id,
    product_name,
    COUNT(*)                          AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) AS incoming,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END) AS outgoing,
    ROUND(
        SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                 AS incoming_pct
FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name
ORDER BY total_calls DESC
LIMIT 20;

-- 1.5b  Category level 1 distribution
SELECT
    category_level_1,
    COUNT(*)                          AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct_share
FROM call_logs_final
GROUP BY category_level_1
ORDER BY total_calls DESC;

-- 1.5c  Category level 2 distribution (filtered to populated values)
SELECT
    category_level_2,
    COUNT(*) AS total_calls
FROM call_logs_final
WHERE category_level_2 != 'N/A - Level 2'
GROUP BY category_level_2
ORDER BY total_calls DESC;

-- 1.5d  Category hierarchy drill-down (L1 → L2 combos)
SELECT
    category_level_1,
    category_level_2,
    COUNT(*) AS total_calls
FROM call_logs_final
WHERE category_level_1 != 'Uncategorized'
  AND category_level_2 != 'N/A - Level 2'
GROUP BY category_level_1, category_level_2
ORDER BY total_calls DESC
LIMIT 20;


-- =============================================================================
-- SECTION 1.6  FORM & TICKET ANALYSIS
-- =============================================================================

-- 1.6a  Form category distribution
SELECT
    form_category,
    COUNT(*)                          AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct_share
FROM call_logs_final
GROUP BY form_category
ORDER BY total_calls DESC;

-- 1.6b  Top 10 form names by volume
SELECT
    form_name,
    COUNT(*) AS total_calls
FROM call_logs_final
WHERE form_name NOT IN ('Unlogged_No_Data', 'Missing_Logged_Data')
GROUP BY form_name
ORDER BY total_calls DESC
LIMIT 10;

-- 1.6c  Top 5 form names workload concentration
WITH ranked_forms AS (
    SELECT form_name, COUNT(*) AS vol
    FROM call_logs_final
    GROUP BY form_name
    ORDER BY vol DESC
    LIMIT 5
)
SELECT
    SUM(vol)                          AS top_5_total_calls,
    ROUND(SUM(vol) * 100.0 / (SELECT COUNT(*) FROM call_logs_final), 2) AS workload_pct
FROM ranked_forms;

-- 1.6d  Ticket status distribution
SELECT
    ticket_status,
    COUNT(*)                          AS total_calls,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct_share
FROM call_logs_final
GROUP BY ticket_status
ORDER BY total_calls DESC;

-- 1.6e  Issue category top 20
SELECT
    category                          AS issue_category,
    COUNT(*)                          AS total_occurrences
FROM call_logs_final
WHERE category NOT IN ('No_Issue_Reported', 'Unlogged_No_Data', 'Missing_logged_data')
GROUP BY category
ORDER BY total_occurrences DESC
LIMIT 20;


-- =============================================================================
-- SECTION 1.7  LOGGING COMPLIANCE AUDIT
-- =============================================================================

-- 1.7a  Overall logging rate
SELECT
    ROUND(
        SUM(CASE WHEN log_status = 'logged' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                 AS logging_rate_pct
FROM call_logs_final;

-- 1.7b  Compliance by form category (top 10 categories)
SELECT
    form_category,
    COUNT(*)                          AS total_calls,
    SUM(CASE WHEN log_status = 'logged'   THEN 1 ELSE 0 END) AS logged,
    SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END) AS unlogged,
    ROUND(
        SUM(CASE WHEN log_status = 'logged' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                 AS compliance_pct
FROM call_logs_final
GROUP BY form_category
ORDER BY total_calls DESC
LIMIT 10;

-- 1.7c  Unlogged calls date range and volume
SELECT
    MIN(DATE(call_timestamp))         AS first_unlogged_date,
    MAX(DATE(call_timestamp))         AS last_unlogged_date,
    COUNT(*)                          AS total_unlogged_calls
FROM call_logs_final
WHERE log_status = 'unlogged';

-- 1.7d  Daily unlogged spike detection
SELECT
    DATE(call_timestamp)              AS call_date,
    COUNT(*)                          AS total_calls,
    SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END) AS unlogged_calls,
    ROUND(
        SUM(CASE WHEN log_status = 'unlogged' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                 AS daily_unlogged_pct
FROM call_logs_final
GROUP BY DATE(call_timestamp)
ORDER BY daily_unlogged_pct DESC
LIMIT 10;


-- =============================================================================
-- SECTION 1.8  CUSTOMER ENGAGEMENT SIGNALS
--              (Important inputs for churn label and feature engineering)
-- =============================================================================

-- 1.8a  Per-product call volume + incoming ratio (key churn signal)
SELECT
    product_id,
    product_name,
    COUNT(*)                          AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) AS incoming_calls,
    SUM(CASE WHEN call_type = 'Outgoing' THEN 1 ELSE 0 END) AS outgoing_calls,
    ROUND(
        SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    )                                 AS incoming_pct,
    MIN(DATE(call_timestamp))         AS first_call_date,
    MAX(DATE(call_timestamp))         AS last_call_date,
    DATEDIFF(
        MAX(DATE(call_timestamp)),
        MIN(DATE(call_timestamp))
    )                                 AS active_day_span
FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name
ORDER BY total_calls DESC
LIMIT 30;

-- 1.8b  Products with zero incoming calls (no student-initiated contact)
SELECT
    product_id,
    product_name,
    COUNT(*)                          AS total_calls,
    SUM(CASE WHEN call_type = 'Incoming' THEN 1 ELSE 0 END) AS incoming_calls
FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name
HAVING incoming_calls = 0
ORDER BY total_calls DESC;

-- 1.8c  Products active in first half (Dec 16-31) but silent in second half (Jan 1-14)
--       These are the strongest churn candidates
SELECT
    product_id,
    product_name,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END) AS first_half_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-01' AND '2026-01-14' THEN 1 ELSE 0 END) AS second_half_calls
FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name
HAVING first_half_calls > 0
   AND second_half_calls = 0
ORDER BY first_half_calls DESC;

-- 1.8d  Per-product week-over-week call volume (churn trend view)
SELECT
    product_id,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-22' THEN 1 ELSE 0 END) AS week1_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-23' AND '2025-12-29' THEN 1 ELSE 0 END) AS week2_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-30' AND '2026-01-05' THEN 1 ELSE 0 END) AS week3_calls,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-06' AND '2026-01-14' THEN 1 ELSE 0 END) AS week4_calls
FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id
ORDER BY week4_calls ASC
LIMIT 30;

-- 1.8e  Products with >50% volume drop (second half vs first half)
SELECT
    product_id,
    product_name,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END) AS first_half,
    SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-01' AND '2026-01-14' THEN 1 ELSE 0 END) AS second_half,
    ROUND(
        (SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2026-01-01' AND '2026-01-14' THEN 1 ELSE 0 END)
        - SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END))
        * 100.0
        / NULLIF(SUM(CASE WHEN DATE(call_timestamp) BETWEEN '2025-12-16' AND '2025-12-31' THEN 1 ELSE 0 END), 0),
        2
    )                                 AS volume_change_pct
FROM call_logs_final
WHERE product_id NOT IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name
HAVING first_half > 0
   AND volume_change_pct < -50
ORDER BY volume_change_pct ASC;


-- =============================================================================
-- SECTION 1.9  DATA COMPLETENESS SCORECARD
-- =============================================================================
SELECT
    COUNT(*)                                                              AS total_records,

    -- Timestamp
    ROUND(SUM(CASE WHEN call_timestamp IS NOT NULL THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)
                                                                          AS timestamp_complete_pct,

    -- Product
    ROUND(SUM(CASE WHEN product_id NOT IN ('PID_Missing','PID_Not_Assigned')
                   THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)            AS product_id_complete_pct,

    -- Department
    ROUND(SUM(CASE WHEN agent_department NOT IN ('Unknown','Unlogged_Interaction')
                   THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)            AS department_complete_pct,

    -- Category L1
    ROUND(SUM(CASE WHEN category_level_1 != 'Uncategorized'
                   THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)            AS cat_l1_complete_pct,

    -- Form category
    ROUND(SUM(CASE WHEN form_category NOT IN ('Missing_Logged_Data','Unlogged_No_Data')
                   THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)            AS form_cat_complete_pct,

    -- Ticket status
    ROUND(SUM(CASE WHEN ticket_status NOT IN ('Open_Unassigned','No Ticket Found','Unlogged_No_Data')
                   THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)            AS ticket_complete_pct,

    -- Description
    ROUND(SUM(CASE WHEN description NOT IN ('No Description Provided','No Description - Unlogged')
                   THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)            AS description_complete_pct
FROM call_logs_final;


-- =============================================================================
-- END OF PHASE 1 — EDA & PROFILING
-- =============================================================================
