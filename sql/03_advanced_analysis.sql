-- =====================================================================
-- 03_advanced_analysis.sql
-- Advanced SQL on the employee data: CTEs, a recursive CTE, window
-- functions (ROW_NUMBER, LAG, AVG OVER), a view and a stored procedure.
-- Requires MySQL 8.0+. Run 01_setup.sql and import the CSVs first.
-- =====================================================================
USE employee_large;

-- ---------------------------------------------------------------------
-- 20. Top 3 earners per department (CTE + ROW_NUMBER)
-- Business use: who drives each department's payroll?
-- ---------------------------------------------------------------------
WITH ranked AS (
    SELECT emp_id,
           CONCAT(first_name, ' ', last_name) AS emp_name,
           dept, role, salary,
           ROW_NUMBER() OVER (PARTITION BY dept ORDER BY salary DESC, emp_id) AS salary_rank
    FROM emp_record
    WHERE role <> 'PRESIDENT'
)
SELECT dept, salary_rank, emp_id, emp_name, role, salary
FROM ranked
WHERE salary_rank <= 3
ORDER BY dept, salary_rank;

-- ---------------------------------------------------------------------
-- 21. Pay relative to the department average (AVG OVER)
-- Business use: spot unusually high or low pay inside a department.
-- ---------------------------------------------------------------------
SELECT emp_id,
       CONCAT(first_name, ' ', last_name) AS emp_name,
       dept, role, salary,
       ROUND(AVG(salary) OVER (PARTITION BY dept), 0) AS dept_avg_salary,
       ROUND((salary / AVG(salary) OVER (PARTITION BY dept) - 1) * 100, 1) AS pct_vs_dept_avg
FROM emp_record
WHERE role <> 'PRESIDENT'
ORDER BY pct_vs_dept_avg DESC
LIMIT 15;

-- ---------------------------------------------------------------------
-- 22. Retention risk: strong performers paid well below their peers
-- Peers = same role AND same country (pay varies by country, so comparing
-- across countries would be unfair). Rating >= 4 and at least 5% below the
-- peer average. (Raise or lower the 0.95 below to tighten or loosen the flag.)
-- ---------------------------------------------------------------------
WITH peer_pay AS (
    SELECT emp_id,
           CONCAT(first_name, ' ', last_name) AS emp_name,
           role, country, salary, emp_rating,
           AVG(salary) OVER (PARTITION BY role, country) AS peer_avg
    FROM emp_record
    WHERE role LIKE '%DATA SCIENTIST'
)
SELECT emp_id, emp_name, role, country, emp_rating, salary,
       ROUND(peer_avg, 0) AS peer_avg_salary,
       ROUND((salary / peer_avg - 1) * 100, 1) AS pct_vs_peers
FROM peer_pay
WHERE emp_rating >= 4
  AND salary < 0.95 * peer_avg
ORDER BY pct_vs_peers;

-- ---------------------------------------------------------------------
-- 23. Org chart with a recursive CTE
-- Walks the manager_id links from the top (no manager) downward.
-- ---------------------------------------------------------------------
-- 23a. Headcount at each level of the hierarchy
WITH RECURSIVE org AS (
    SELECT emp_id, manager_id, 1 AS lvl
    FROM emp_record
    WHERE manager_id IS NULL
    UNION ALL
    SELECT e.emp_id, e.manager_id, o.lvl + 1
    FROM emp_record e
    JOIN org o ON e.manager_id = o.emp_id
)
SELECT lvl AS org_level, COUNT(*) AS people
FROM org
GROUP BY lvl
ORDER BY lvl;

-- 23b. Reporting chains for leadership (President + Managers)
WITH RECURSIVE org AS (
    SELECT emp_id,
           CONCAT(first_name, ' ', last_name) AS emp_name,
           role, dept, manager_id, 1 AS lvl,
           CAST(emp_id AS CHAR(200)) AS chain
    FROM emp_record
    WHERE manager_id IS NULL
    UNION ALL
    SELECT e.emp_id,
           CONCAT(e.first_name, ' ', e.last_name),
           e.role, e.dept, e.manager_id, o.lvl + 1,
           CONCAT(o.chain, ' > ', e.emp_id)
    FROM emp_record e
    JOIN org o ON e.manager_id = o.emp_id
)
SELECT lvl, emp_id, emp_name, role, dept, chain
FROM org
WHERE role IN ('PRESIDENT', 'MANAGER')
ORDER BY chain;

-- ---------------------------------------------------------------------
-- 24. Project timeline per domain (LAG)
-- Business use: how soon after one project closes does the next begin?
-- A negative gap means the projects overlapped.
-- ---------------------------------------------------------------------
SELECT domain, project_id, proj_name, status, start_date, closure_date,
       DATEDIFF(closure_date, start_date) AS duration_days,
       DATEDIFF(start_date,
                LAG(closure_date) OVER (PARTITION BY domain ORDER BY start_date)
       ) AS days_since_prev_close
FROM project
ORDER BY domain, start_date;

-- ---------------------------------------------------------------------
-- 25. Typical project length by domain and status
-- ---------------------------------------------------------------------
SELECT domain, status,
       COUNT(*) AS projects,
       ROUND(AVG(DATEDIFF(closure_date, start_date)), 0) AS avg_days_start_to_close
FROM project
GROUP BY domain, status
ORDER BY domain, status;

-- ---------------------------------------------------------------------
-- 26. Projects at risk (CTE + subquery)
-- Flag an unfinished project (DELAYED or WIP) when its team is a single person
-- or its average rating is below the company average.
-- ---------------------------------------------------------------------
WITH team AS (
    SELECT p.project_id, p.proj_name, p.domain, p.status,
           COUNT(e.emp_id)             AS team_size,
           ROUND(AVG(e.emp_rating), 2) AS avg_team_rating
    FROM project p
    LEFT JOIN emp_record e ON e.proj_id = p.project_id
    GROUP BY p.project_id, p.proj_name, p.domain, p.status
)
SELECT t.*,
       CASE
           WHEN t.status IN ('DELAYED', 'WIP')
                AND (t.team_size < 2
                     OR t.avg_team_rating < (SELECT AVG(emp_rating)
                                             FROM emp_record))
           THEN 'AT RISK'
           ELSE 'OK'
       END AS risk_flag
FROM team t
ORDER BY risk_flag, t.status, t.project_id;

-- ---------------------------------------------------------------------
-- 27. Department scorecard (view)
-- One row per department; reusable by dashboards and the procedure below.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW dept_scorecard AS
SELECT dept,
       COUNT(*)                                            AS headcount,
       SUM(salary)                                         AS payroll,
       ROUND(AVG(salary), 0)                               AS avg_salary,
       ROUND(AVG(emp_rating), 2)                           AS avg_rating,
       ROUND(100 * SUM(emp_rating >= 4) / COUNT(*), 1)     AS pct_high_performers,
       ROUND(AVG(exp), 1)                                  AS avg_experience
FROM emp_record
GROUP BY dept;

SELECT * FROM dept_scorecard ORDER BY avg_rating DESC;

-- ---------------------------------------------------------------------
-- 28. Stored procedure: one-call department report
-- Returns the scorecard row plus the 5 highest-rated non-managers.
-- Usage: CALL sp_department_report('FINANCE');
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_department_report;
DELIMITER //
CREATE PROCEDURE sp_department_report(IN p_dept VARCHAR(20))
BEGIN
    SELECT * FROM dept_scorecard WHERE dept = p_dept;

    SELECT emp_id,
           CONCAT(first_name, ' ', last_name) AS emp_name,
           role, salary, emp_rating
    FROM emp_record
    WHERE dept = p_dept
      AND role <> 'MANAGER'
    ORDER BY emp_rating DESC, salary DESC
    LIMIT 5;
END //
DELIMITER ;

CALL sp_department_report('FINANCE');
