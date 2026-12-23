-- =====================================================================
-- 04_performance_demo.sql
-- Shows how indexes change a query plan, using EXPLAIN.
-- Run on employee_large, which has the indexes created in 01_setup.sql. Run the statements ONE AT A TIME and
-- compare the EXPLAIN output (type, key, rows) between steps.
--
-- Honest caveat: with only 600 rows MySQL may choose a full table scan even
-- when an index exists, because scanning 600 rows is already cheap. To see a
-- clear difference, regenerate a bigger dataset, for example:
--   powershell -ExecutionPolicy Bypass -File scripts\generate_synthetic_data.ps1 -Employees 20000
-- and reload employee_large.
-- =====================================================================
USE employee_large;

-- The query we are tuning: high performers in one department.
-- Step 1: baseline WITH the single-column index on dept.
EXPLAIN
SELECT emp_id, first_name, last_name, emp_rating
FROM emp_record
WHERE dept = 'FINANCE' AND emp_rating >= 4;

-- Step 2: remove the index and look again (expect type = ALL, key = NULL).
ALTER TABLE emp_record DROP INDEX idx_emp_dept;

EXPLAIN
SELECT emp_id, first_name, last_name, emp_rating
FROM emp_record
WHERE dept = 'FINANCE' AND emp_rating >= 4;

-- Step 3: add a composite index that matches the filter (dept, then rating).
CREATE INDEX idx_emp_dept_rating ON emp_record (dept, emp_rating);

EXPLAIN
SELECT emp_id, first_name, last_name, emp_rating
FROM emp_record
WHERE dept = 'FINANCE' AND emp_rating >= 4;

-- Step 4: measured timing (MySQL 8.0.18+). Compare actual time and rows.
EXPLAIN ANALYZE
SELECT emp_id, first_name, last_name, emp_rating
FROM emp_record
WHERE dept = 'FINANCE' AND emp_rating >= 4;

-- Step 5: restore the index set created in 01_setup.sql.
CREATE INDEX idx_emp_dept ON emp_record (dept);
-- (idx_emp_dept_rating can stay; it only helps.)
