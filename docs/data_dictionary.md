# Data dictionary

Three tables in the `employee_large` database. All data is synthetic, generated
by `scripts/generate_synthetic_data.ps1` (seed 42); it contains no real people.

## emp_record (one row per employee)
| Column | Type | Description |
|---|---|---|
| emp_id | VARCHAR(10), PK | Employee ID (`E0001`) |
| first_name, last_name | VARCHAR(30) | Name |
| gender | CHAR(1) | `M` or `F` |
| role | VARCHAR(30) | `PRESIDENT`, `MANAGER`, or a data-scientist level (`JUNIOR`, `ASSOCIATE`, `SENIOR`, `LEAD DATA SCIENTIST`) |
| dept | VARCHAR(20) | `FINANCE`, `HEALTHCARE`, `AUTOMOTIVE`, `RETAIL`, or `ALL` (the President) |
| exp | INT | Years of experience |
| country, continent | VARCHAR(20) | Work location |
| salary | INT | Salary (no currency or pay period is defined) |
| emp_rating | INT | Performance rating, 1 (low) to 5 (high) |
| manager_id | VARCHAR(10), FK | Self-reference to `emp_record.emp_id`; NULL for the President |
| proj_id | VARCHAR(10), FK | Current project (`project.project_id`); NULL if unassigned |

## data_science_team (the data scientists)
Same columns as `emp_record` up to `continent`, without salary, rating,
manager or project. `emp_id` is a foreign key to `emp_record`.

## project
| Column | Type | Description |
|---|---|---|
| project_id | VARCHAR(10), PK | Project ID |
| proj_name | VARCHAR(60) | Project name |
| domain | VARCHAR(20) | Business domain; matches `emp_record.dept` |
| start_date, closure_date | DATE | Start and (planned or actual) closure |
| dev_qtr | CHAR(2) | Calendar quarter of the start date |
| status | VARCHAR(10) | `DONE`, `WIP` (in progress), `DELAYED`, `YTS` (yet to start) |

## Design notes
- The CSVs write missing `manager_id` / `proj_id` values as the text `NULL`;
  `sql/01_setup.sql` converts them to real NULLs after import.
- About 6-7% of data scientists deliberately hold a title that differs from the
  experience standard, so the title check (query 11) has something to find.
