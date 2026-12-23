-- =====================================================================
-- 02_analysis.sql
-- Employee database analysis (MySQL 8+). Each section: business question,
-- then the query. Run 01_setup.sql and import the CSVs first.
-- =====================================================================
USE employee_large;

-- ---------------------------------------------------------------------
-- 1. Employee directory
-- Question: list every employee with their department details.
-- ---------------------------------------------------------------------
SELECT emp_id, first_name, last_name, gender, dept
FROM emp_record;

-- ---------------------------------------------------------------------
-- 2. Performance bands
-- Question: classify employees by rating (<2, 2-4, >4).
-- (Labels every employee with a band rather than filtering, since the three
-- ranges together cover all possible ratings.)
-- ---------------------------------------------------------------------
SELECT emp_id, first_name, last_name, gender, dept, emp_rating,
       CASE
           WHEN emp_rating < 2  THEN 'Below expectations'
           WHEN emp_rating > 4  THEN 'Exceeds expectations'
           ELSE 'Meets expectations'
       END AS rating_band
FROM emp_record
ORDER BY emp_rating;

-- Headcount per band
SELECT CASE
           WHEN emp_rating < 2 THEN 'Below expectations'
           WHEN emp_rating > 4 THEN 'Exceeds expectations'
           ELSE 'Meets expectations'
       END AS rating_band,
       COUNT(*) AS employees
FROM emp_record
GROUP BY rating_band;

-- ---------------------------------------------------------------------
-- 3. Finance team names (string concatenation)
-- ---------------------------------------------------------------------
SELECT CONCAT(first_name, ' ', last_name) AS name
FROM emp_record
WHERE dept = 'FINANCE';

-- ---------------------------------------------------------------------
-- 4. Leadership roles
-- ---------------------------------------------------------------------
SELECT emp_id, first_name, role, dept
FROM emp_record
WHERE role IN ('MANAGER', 'PRESIDENT', 'CEO');

-- ---------------------------------------------------------------------
-- 5. Healthcare + Finance employees combined with UNION
-- (UNION combines the two result sets and removes duplicate rows.)
-- ---------------------------------------------------------------------
SELECT CONCAT(first_name, ' ', last_name) AS employee, dept
FROM emp_record WHERE dept = 'HEALTHCARE'
UNION
SELECT CONCAT(first_name, ' ', last_name) AS employee, dept
FROM emp_record WHERE dept = 'FINANCE';

-- ---------------------------------------------------------------------
-- 6. Rating vs. best in department (window function)
-- ---------------------------------------------------------------------
SELECT emp_id, first_name, last_name, role, dept, emp_rating,
       MAX(emp_rating) OVER (PARTITION BY dept) AS dept_max_rating
FROM emp_record
ORDER BY dept, emp_rating DESC;

-- ---------------------------------------------------------------------
-- 7. Salary range per role
-- (GROUP BY is cleaner than DISTINCT over window functions.)
-- ---------------------------------------------------------------------
SELECT role,
       MIN(salary) AS min_salary,
       MAX(salary) AS max_salary
FROM emp_record
GROUP BY role
ORDER BY max_salary DESC;

-- ---------------------------------------------------------------------
-- 8. Experience ranking
-- RANK leaves gaps after ties; DENSE_RANK shown for comparison.
-- ---------------------------------------------------------------------
SELECT emp_id,
       CONCAT(first_name, ' ', last_name) AS emp_name,
       exp,
       RANK()       OVER (ORDER BY exp DESC) AS exp_rank,
       DENSE_RANK() OVER (ORDER BY exp DESC) AS exp_dense_rank
FROM emp_record;

-- ---------------------------------------------------------------------
-- 9. View: employees earning more than 6000, by country
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW employee_country AS
SELECT emp_id,
       CONCAT(first_name, ' ', last_name) AS emp_name,
       country,
       salary
FROM emp_record
WHERE salary > 6000;

SELECT * FROM employee_country ORDER BY country, salary DESC;

-- ---------------------------------------------------------------------
-- 10. Experienced employees (> 10 years) using a nested query
-- (Nested query: the inner SELECT finds the matching IDs, the outer returns details.)
-- ---------------------------------------------------------------------
SELECT emp_id, CONCAT(first_name, ' ', last_name) AS emp_name, exp
FROM emp_record
WHERE emp_id IN (SELECT emp_id FROM emp_record WHERE exp > 10)
ORDER BY exp DESC;

-- ---------------------------------------------------------------------
-- 11. Stored function: standard job title by experience
-- Standard: <=2 JUNIOR, >2-5 ASSOCIATE, >5-10 SENIOR, >10-12 LEAD,
--           >12-16 MANAGER. Anything else returns NULL -> flagged below.
-- The parameter is named p_exp so it does not shadow the exp column, and the
-- check runs in a SELECT so the source table is never altered.
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS check_profile;
DELIMITER //
CREATE FUNCTION check_profile(p_exp INT)
RETURNS VARCHAR(30)
DETERMINISTIC
BEGIN
    RETURN CASE
        WHEN p_exp <= 2  THEN 'JUNIOR DATA SCIENTIST'
        WHEN p_exp <= 5  THEN 'ASSOCIATE DATA SCIENTIST'
        WHEN p_exp <= 10 THEN 'SENIOR DATA SCIENTIST'
        WHEN p_exp <= 12 THEN 'LEAD DATA SCIENTIST'
        WHEN p_exp <= 16 THEN 'MANAGER'
        ELSE NULL
    END;
END //
DELIMITER ;

SELECT emp_id, exp, role AS current_role,
       check_profile(exp) AS standard_role,
       CASE WHEN role = check_profile(exp) THEN 'Match' ELSE 'Mismatch' END AS profile_check
FROM data_science_team
ORDER BY exp;

-- ---------------------------------------------------------------------
-- 12. Bonus: 5% of salary x rating
-- ---------------------------------------------------------------------
SELECT emp_id, emp_rating, salary,
       ROUND(0.05 * salary * emp_rating, 2) AS emp_bonus
FROM emp_record
ORDER BY emp_bonus DESC;

-- ---------------------------------------------------------------------
-- 13. Average salary by continent and country
-- ROLLUP gives country rows, continent subtotals, and a grand total.
-- ---------------------------------------------------------------------
SELECT continent, country, ROUND(AVG(salary), 2) AS avg_salary
FROM emp_record
GROUP BY continent, country WITH ROLLUP;

-- =====================================================================
-- PROJECT ANALYSIS (uses the project table; needs the cleanup in
-- 01_setup.sql so 'NA'/'NULL' proj_id values are real NULLs)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 14. Project portfolio by status
-- ---------------------------------------------------------------------
SELECT status, COUNT(*) AS projects
FROM project
GROUP BY status
ORDER BY projects DESC;

-- ---------------------------------------------------------------------
-- 15. Team size, payroll cost and average rating per project
-- ---------------------------------------------------------------------
SELECT p.project_id,
       p.proj_name,
       p.status,
       COUNT(e.emp_id)             AS team_size,
       SUM(e.salary)               AS team_salary,
       ROUND(AVG(e.emp_rating), 2) AS avg_team_rating
FROM project p
LEFT JOIN emp_record e ON e.proj_id = p.project_id
GROUP BY p.project_id, p.proj_name, p.status
ORDER BY team_salary DESC;

-- ---------------------------------------------------------------------
-- 16. Projects not yet delivered, with their team members
-- (anything not DONE: DELAYED, WIP, or YTS = yet to start)
-- ---------------------------------------------------------------------
SELECT p.project_id, p.proj_name, p.status,
       CONCAT(e.first_name, ' ', e.last_name) AS team_member,
       e.role, e.emp_rating
FROM project p
JOIN emp_record e ON e.proj_id = p.project_id
WHERE p.status <> 'DONE'
ORDER BY FIELD(p.status, 'DELAYED', 'WIP', 'YTS'), p.project_id, e.emp_rating;

-- ---------------------------------------------------------------------
-- 17. Employees with no project assignment
-- ---------------------------------------------------------------------
SELECT e.emp_id, CONCAT(e.first_name, ' ', e.last_name) AS emp_name,
       e.role, e.dept
FROM emp_record e
LEFT JOIN project p ON p.project_id = e.proj_id
WHERE p.project_id IS NULL
ORDER BY e.role, e.emp_id;

-- ---------------------------------------------------------------------
-- 18. Data check: is anyone staffed on a project outside their department?
-- Returns zero rows when every assignment matches the project's domain.
-- ---------------------------------------------------------------------
SELECT e.emp_id, e.dept AS employee_dept, p.project_id, p.domain AS project_domain
FROM emp_record e
JOIN project p ON p.project_id = e.proj_id
WHERE e.dept <> p.domain;

-- ---------------------------------------------------------------------
-- 19. Manager span of control (self-join)
-- ---------------------------------------------------------------------
SELECT m.emp_id AS manager_id,
       CONCAT(m.first_name, ' ', m.last_name) AS manager,
       m.role,
       COUNT(e.emp_id)             AS direct_reports,
       ROUND(AVG(e.emp_rating), 2) AS avg_report_rating
FROM emp_record m
JOIN emp_record e ON e.manager_id = m.emp_id
GROUP BY m.emp_id, m.first_name, m.last_name, m.role
ORDER BY direct_reports DESC;
