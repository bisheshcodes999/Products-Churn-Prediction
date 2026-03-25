/* =============================================================================
   PROJECT : Customer Call Logs – Churn Prediction
   PHASE   : 0 — Data Cleaning & Standardization
   TABLE   : call_logs_poush  →  call_logs_final
   PURPOSE : Produce a clean, analytics-ready table from raw call log data
   NOTE    : Run sections top-to-bottom in order. Each section is safe to re-run.
   =============================================================================*/

USE customer_call_logs_churn;


-- =============================================================================
-- SECTION 0.1  SCHEMA INSPECTION
-- =============================================================================
DESCRIBE call_logs_poush;
SELECT * FROM call_logs_poush LIMIT 10;

SELECT COUNT(*) AS total_raw_records FROM call_logs_poush;


-- =============================================================================
-- SECTION 0.2  RAW DATA BACKUP
-- =============================================================================
DROP TABLE IF EXISTS call_logs_backup;

CREATE TABLE call_logs_backup AS
SELECT * FROM call_logs_poush;

-- Verify backup
SELECT COUNT(*) AS backup_row_count FROM call_logs_backup;


-- =============================================================================
-- SECTION 0.3  TIMESTAMP STANDARDIZATION
--              Merge call_date + call_time → single DATETIME column
-- =============================================================================
ALTER TABLE call_logs_backup
    ADD COLUMN call_timestamp DATETIME AFTER call_time;

UPDATE call_logs_backup
SET call_timestamp = CAST(CONCAT(call_date, ' ', call_time) AS DATETIME)
WHERE call_date IS NOT NULL
  AND call_time IS NOT NULL;

-- Verify: should be 0 nulls if all rows had valid date+time
SELECT COUNT(*) AS timestamp_nulls
FROM call_logs_backup
WHERE call_timestamp IS NULL;

-- Drop originals once verified
ALTER TABLE call_logs_backup DROP COLUMN call_date;
ALTER TABLE call_logs_backup DROP COLUMN call_time;


-- =============================================================================
-- SECTION 0.4  CRITICAL FIELD NULL CHECK
-- =============================================================================
SELECT 'call_type'   AS field, COUNT(*) AS nulls FROM call_logs_backup WHERE call_type   IS NULL
UNION ALL
SELECT 'log_status',                COUNT(*)      FROM call_logs_backup WHERE log_status  IS NULL
UNION ALL
SELECT 'agent_name',                COUNT(*)      FROM call_logs_backup WHERE agent_name  IS NULL
UNION ALL
SELECT 'call_status',               COUNT(*)      FROM call_logs_backup WHERE call_status IS NULL;


-- =============================================================================
-- SECTION 0.5  AGENT DEPARTMENT CLEANING
--              Step A: fill blanks/nulls based on context
--              Step B: normalise inconsistent spellings
-- =============================================================================

-- Step A: context-based fill
UPDATE call_logs_backup
SET agent_department = CASE
    WHEN log_status = 'unlogged'
         THEN 'Unlogged_Interaction'
    WHEN call_type = 'Outgoing'
         AND (agent_department IS NULL OR TRIM(agent_department) = '')
         THEN 'Outbound_Interaction'
    WHEN agent_department IS NULL OR TRIM(agent_department) = ''
         THEN 'Unknown'
    ELSE agent_department
END;

-- Step B: spelling/format normalisation
UPDATE call_logs_backup
SET agent_department = CASE
    WHEN agent_department IN ('SEE,Team Pratibha', 'SEE - Team Pratibha', 'see,Team Pratibha')
         THEN 'SEE - Team Pratibha'
    WHEN agent_department IN ('SEE,Team Smriti',   'SEE - Team Smriti',   'see,Team Smriti')
         THEN 'SEE - Team Smriti'
    WHEN agent_department IN ('SEE,Team Poshan',   'SEE - Team Poshan',   'SEE,Team Poshan')
         THEN 'SEE - Team Poshan'
    WHEN agent_department IN ('SEE,Team Samyata',  'SEE - Team Samyata',  'see,Team Samyata')
         THEN 'SEE - Team Samyata'
    WHEN agent_department IN ('Ag Books,Sales', 'Ag Books - Sales')
         THEN 'Ag Books - Sales'
    WHEN agent_department IN ('Sales-Loksewa', 'Sales - Loksewa')
         THEN 'Sales - Loksewa'
    WHEN agent_department IN ('SCU-Loksewa', 'SCU - Loksewa')
         THEN 'SCU - Loksewa'
    WHEN agent_department IN ('Languagesikau', 'Language Sikau', 'Language')
         THEN 'Language Sikau'
    WHEN agent_department = 'science'
         THEN 'Science'
    WHEN agent_department = 'SEE'
         THEN 'SEE'
    ELSE agent_department
END;

-- Verify distinct departments after cleaning
SELECT DISTINCT agent_department
FROM call_logs_backup
ORDER BY agent_department;


-- =============================================================================
-- SECTION 0.6  CATEGORY LEVEL 1–3 NULL HANDLING
-- =============================================================================
UPDATE call_logs_backup
SET
    category_level_1 = COALESCE(NULLIF(TRIM(category_level_1), ''), 'Uncategorized'),
    category_level_2 = COALESCE(NULLIF(TRIM(category_level_2), ''), 'N/A - Level 2'),
    category_level_3 = COALESCE(NULLIF(TRIM(category_level_3), ''), 'N/A - Level 3');

-- Verify
SELECT
    SUM(CASE WHEN category_level_1 = 'Uncategorized' THEN 1 ELSE 0 END) AS l1_filled,
    SUM(CASE WHEN category_level_2 = 'N/A - Level 2' THEN 1 ELSE 0 END) AS l2_filled,
    SUM(CASE WHEN category_level_3 = 'N/A - Level 3' THEN 1 ELSE 0 END) AS l3_filled
FROM call_logs_backup;


-- =============================================================================
-- SECTION 0.7  REMOVE TEST DATA
-- =============================================================================
-- Preview before delete
SELECT COUNT(*) AS test_rows_to_remove
FROM call_logs_backup
WHERE LOWER(category_level_1) = 'test';

DELETE FROM call_logs_backup
WHERE LOWER(category_level_1) = 'test';


-- =============================================================================
-- SECTION 0.8  PRODUCT ID & PRODUCT NAME STANDARDIZATION
-- =============================================================================
ALTER TABLE call_logs_backup
    MODIFY COLUMN product_id VARCHAR(50);

UPDATE call_logs_backup
SET product_id = CASE
    WHEN product_id IS NULL OR TRIM(product_id) = '' THEN 'PID_Missing'
    WHEN TRIM(product_id) = '0'                      THEN 'PID_Not_Assigned'
    ELSE TRIM(product_id)
END;

UPDATE call_logs_backup
SET product_name = COALESCE(NULLIF(TRIM(product_name), ''), 'Missing Product Name');

-- Verify
SELECT product_id, product_name, COUNT(*) AS cnt
FROM call_logs_backup
WHERE product_id IN ('PID_Missing', 'PID_Not_Assigned')
GROUP BY product_id, product_name;


-- =============================================================================
-- SECTION 0.9  FORM, TICKET & DESCRIPTION STANDARDIZATION
--              Context: if unlogged → no form data is expected
-- =============================================================================
UPDATE call_logs_backup
SET
    form_name = CASE
        WHEN log_status = 'unlogged'
             AND (form_name IS NULL OR TRIM(form_name) = '')   THEN 'Unlogged_No_Data'
        WHEN form_name IS NULL OR TRIM(form_name) = ''         THEN 'Missing_Logged_Data'
        ELSE form_name
    END,

    form_category = CASE
        WHEN log_status = 'unlogged'
             AND (form_category IS NULL OR TRIM(form_category) = '') THEN 'Unlogged_No_Data'
        WHEN form_category IS NULL OR TRIM(form_category) = ''       THEN 'Missing_Logged_Data'
        ELSE form_category
    END,

    ticket_status = CASE
        WHEN log_status = 'unlogged'
             AND (ticket_status IS NULL OR TRIM(ticket_status) = '') THEN 'Unlogged_No_Data'
        WHEN ticket_status IS NULL OR TRIM(ticket_status) = ''       THEN 'Open_Unassigned'
        ELSE ticket_status
    END,

    description = CASE
        WHEN log_status = 'unlogged'
             AND (description IS NULL OR TRIM(description) = '')     THEN 'No Description - Unlogged'
        WHEN description IS NULL OR TRIM(description) = ''           THEN 'No Description Provided'
        ELSE description
    END;


-- =============================================================================
-- SECTION 0.10  TICKET STATUS NORMALISATION
-- =============================================================================
UPDATE call_logs_backup
SET ticket_status = CASE
    WHEN ticket_status IN ('NULL', 'null') THEN 'No Ticket Found'
    WHEN UPPER(ticket_status) = 'ARCHIVED'   THEN 'Archived'
    WHEN UPPER(ticket_status) = 'CLOSED'     THEN 'Closed'
    WHEN UPPER(ticket_status) = 'PROCESSING' THEN 'Processing'
    WHEN UPPER(ticket_status) = 'OPEN'       THEN 'Open'
    WHEN UPPER(ticket_status) = 'ON_HOLD'    THEN 'On Hold'
    WHEN UPPER(ticket_status) = 'RE_OPEN'    THEN 'Reopened'
    ELSE ticket_status
END;

SELECT ticket_status, COUNT(*) AS cnt
FROM call_logs_backup
GROUP BY ticket_status
ORDER BY cnt DESC;


-- =============================================================================
-- SECTION 0.11  JSON CATEGORY PARSING
--              The `category` column contains mixed JSON strings — extract values
-- =============================================================================
UPDATE call_logs_backup
SET category = CASE
    WHEN category LIKE '%"app-related"%'      THEN JSON_UNQUOTE(JSON_EXTRACT(category, '$."app-related"[0]'))
    WHEN category LIKE '%"check-list"%'        THEN JSON_UNQUOTE(JSON_EXTRACT(category, '$."check-list"[0]'))
    WHEN category LIKE '%"issue-category"%'    THEN JSON_UNQUOTE(JSON_EXTRACT(category, '$."issue-category"[0]'))
    WHEN category LIKE '%"new-field-5"%'       THEN JSON_UNQUOTE(JSON_EXTRACT(category, '$."new-field-5"[0]'))
    WHEN category LIKE '%"details"%'           THEN JSON_UNQUOTE(JSON_EXTRACT(category, '$."details"[0]'))
    WHEN category LIKE '%"category"%'          THEN JSON_UNQUOTE(JSON_EXTRACT(category, '$.category'))
    WHEN category IN ('-', '[]', '{"app-related": []}', '')
         THEN CASE
                  WHEN log_status = 'unlogged' THEN 'Unlogged_No_Data'
                  ELSE 'No_Issue_Reported'
              END
    ELSE category
END;

-- Catch any remaining nulls/empty after parsing
UPDATE call_logs_backup
SET category = CASE
    WHEN log_status = 'unlogged' THEN 'Unlogged_No_Data'
    ELSE 'No_Issue_Reported'
END
WHERE category IS NULL
   OR TRIM(category) = ''
   OR category IN ('NULL', '[]');


-- =============================================================================
-- SECTION 0.12  FINAL DATA QUALITY SUMMARY
-- =============================================================================
SELECT
    COUNT(*)                                                                     AS total_rows,
    SUM(CASE WHEN agent_department IN ('Unknown','Unlogged_Interaction')
             THEN 1 ELSE 0 END)                                                  AS uncertain_dept,
    SUM(CASE WHEN product_id IN ('PID_Missing','PID_Not_Assigned')
             THEN 1 ELSE 0 END)                                                  AS uncertain_product,
    SUM(CASE WHEN category = 'No_Issue_Reported'   THEN 1 ELSE 0 END)           AS no_issue_rows,
    SUM(CASE WHEN category = 'Unlogged_No_Data'    THEN 1 ELSE 0 END)           AS unlogged_rows,
    SUM(CASE WHEN form_category = 'Missing_Logged_Data' THEN 1 ELSE 0 END)      AS missing_form_cat,
    SUM(CASE WHEN call_timestamp IS NULL           THEN 1 ELSE 0 END)           AS null_timestamps
FROM call_logs_backup;


-- =============================================================================
-- SECTION 0.13  PROMOTE TO FINAL TABLE
-- =============================================================================
DROP TABLE IF EXISTS call_logs_final;

CREATE TABLE call_logs_final AS
SELECT * FROM call_logs_backup;

-- Final sanity check
SELECT COUNT(*) AS final_row_count FROM call_logs_final;
SELECT * FROM call_logs_final LIMIT 10;

SELECT * 
FROM call_logs_final;

SELECT 
	  COUNT(*) as total_records
FROM call_logs_final;
-- =============================================================================
-- END OF PHASE 0 — DATA CLEANING
-- =============================================================================
