# Food Bank BI Project (SQL Server, Excel, Power BI)

An end-to-end BI project built on three messy extracts from a simulated Egyptian food bank. The data is loaded into SQL Server, cleaned and joined in T-SQL, cross-checked in Excel and reported in Power BI. Cleaning is the core of the work: the source files behave like real exports, not tidy samples.

## The brief

> "I need a proper read on our 2026 numbers before the board meeting. Last quarter's report had totals nobody could reproduce, so whatever you build has to survive someone checking it. What I want to know: how much we raised, how much of it actually turned into food on the table, where it went, and who carried the work. And a monthly view so I can plan Ramadan stock."

## Sources

| File | Rows | Contents |
| --- | --- | --- |
| `finance_donations_2026.csv` | 535 | Donations: donor type, channel, amount (EGP), date, recording volunteer |
| `hr_volunteers_2026.csv` | 44 | HR export: employee ID, name, department code, job title, hire date, employment type, status, manager ID, weekly hours |
| `erp_departments.csv` | 7 | Master data: department code, department name, cost centre |
| `operations_distributions_2026.csv` | 315 | Distributions: date, funding donation, volunteer, governorate, centre, households, boxes |

**Keys**

- `distributions.donation_id` → `donations.donation_id`
- `distributions.volunteer_id` → `volunteers.employee_id`
- `volunteers.dept_code` → `erp_departments.dept_code`

The data is simulated and deliberately carries the problems found in real extracts:

- 59 fully duplicated rows across the three transactional files
- Blank names, offices, hours, boxes and households
- Amounts stored as text, some with "EGP" and stray spaces
- Three date formats per file (`2026-03-14`, `14/03/2026`, `14-Mar-2026`)
- 38 spellings of 8 governorates (English, Arabic, mixed case, stray spaces)
- Two negative amounts and two impossible ones (8.4M and 95M EGP)
- 10 distributions pointing to a donation that does not exist

## Loading

The files are loaded into three raw tables with `BULK INSERT` (`FIRSTROW = 2`, `CODEPAGE = '65001'` for UTF-8). Every column is `nvarchar`, so nothing is typed on import and all cleaning is explicit and reviewable.

## Cleaning (T-SQL)

1. **Find duplicates** with `GROUP BY key HAVING COUNT(*) > 1`: 35 in finance, 4 in HR, 20 in operations.
2. **Keep one row per key** using `ROW_NUMBER() OVER (PARTITION BY key ORDER BY key)`.
3. **Tidy text** with `LTRIM(RTRIM())`, and turn empty strings into NULL with `NULLIF(col, '')`.
4. **Parse dates** with `COALESCE(TRY_CONVERT(date, s, 23), TRY_CONVERT(date, s, 103), TRY_CONVERT(date, s, 106))` (ISO, day-first, then dd-Mon-yyyy). A value that fails to parse returns NULL instead of failing the batch.
5. **Parse amounts** with `TRY_CAST(REPLACE(UPPER(LTRIM(RTRIM(amount_egp))), 'EGP', '') AS decimal(18,2))`.
6. **Standardise governorates** with a `CASE` on `UPPER(LTRIM(RTRIM(governorate)))`, mapping 38 spellings to 8.
7. **Exclude invalid amounts** below 0 or above 1,000,000 EGP (4 rows).

**Result:** 490 donations, 40 volunteers and 295 distributions.

## Data quality log

| File | In | Out | Removed | Kept as is |
| --- | --- | --- | --- | --- |
| Finance | 535 | 490 | 35 duplicates, 4 invalid amounts, 6 missing amounts | 139 rows with no donor name (mostly anonymous individuals) |
| HR | 44 | 40 | 4 duplicates | 6 with no weekly hours; 3 with a department code missing from master data (set to NULL and reported) |
| Operations | 315 | 295 | 20 duplicates | 7 with no boxes, 6 with no households, 10 with an unknown donation, 6 with an unknown volunteer |

**Value check:** 94% of the money raised (6,159,400 of 6,582,300 EGP) is linked to at least one traceable distribution.

## Model

`distributions` is the fact table. It joins to `donations` on `donation_id` and to `volunteers` on `volunteer_id`, both many-to-one with single-direction filtering.

## Measures

```dax
Total Donations   = SUM ( donations[amount_egp] )
Total Boxes       = SUM ( distributions[food_boxes] )
Households Served = SUM ( distributions[beneficiary_households] )
Cost per Box      = DIVIDE ( [Total Donations], [Total Boxes] )
Active Volunteers = CALCULATE (
    DISTINCTCOUNT ( volunteers[employee_id] ),
    volunteers[status] = "Active"
)
```

## Excel cross-check

Three PivotTables on the cleaned distribution extract (boxes by governorate, month and donor type) reproduce the SQL totals before anything is built on them.

## The report

- **Overview:** three KPI cards and five visuals (boxes by governorate, boxes by month, donations by channel, donations by donor type, top 8 volunteers by boxes).

- ### Overview
![Overview dashboard](Dashboard%20OverView.png)

- **The Ask:** cost per box, active volunteers, a governorate table and a written answer to the brief.

### The Ask
![The Ask page](Dashboard%20The%20Ask.png)

## Key findings

- 6,582,300 EGP raised, 12,575 food boxes distributed and 7,824 households served in 2026, at 523.44 EGP per box.
- 94% of the money raised is traceable to a distribution.
- Cairo accounts for 35% of volume, followed by Sharqia (16%) and Dakahlia (13%).
- Volume peaks from February to May (47% of the year) and is lowest in July.
- Companies give 63% of the value but make only 17% of donations. Individuals make 58% of donations but give 5% of the value.
- Bank transfers carry 64% of the money.
- 35 volunteers are active, and the top 8 handle about a third of the boxes.

## Running in production

The report reads directly from SQL Server, so a refresh takes one click. In a live deployment, I would schedule:

- A SQL Server Agent job that loads the day's extract into the raw tables
- A daily 06:00 refresh in Power BI Service, after that load
- An alert if the daily row count falls more than 20% below the 30-day average, to catch a broken export before it reaches the board pack

## Files

- `finance_donations_2026.csv`, `hr_volunteers_2026.csv`, `operations_distributions_2026.csv`: raw source files
- `erp_departments.csv`: master data lookup
- `FOODBANK_SQLQuery.sql`: T-SQL loading and cleaning script
- `Food Bank BI.pbix`: Power BI report
- `FoodBankKPIs.xlsx`: Excel PivotTable cross-check
- `Dashboard OverView.png`, `Dashboard The Ask.png`: report pages

## Notes

The data is simulated for practice and does not come from a real organisation. Every cleaning decision is listed above, so any number in the report can be traced back to the raw files.
