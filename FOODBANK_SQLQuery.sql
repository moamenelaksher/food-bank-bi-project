
CREATE DATABASE FOODBANKBI;

-- جدول التبرعات  
CREATE TABLE dbo.donations_raw (
    donation_id   nvarchar(30),
    donation_date nvarchar(30),
    month         nvarchar(30),
    donor_type    nvarchar(50),
    donor_name    nvarchar(200),
    channel       nvarchar(50),
    amount_egp    nvarchar(50),
    recorded_by   nvarchar(30)
);


-- جدول المتطوعين 
CREATE TABLE dbo.hr_raw (
    employee_id     nvarchar(30),
    full_name       nvarchar(200),
    dept_code       nvarchar(30),
    job_title       nvarchar(50),
    hire_date       nvarchar(30),
    employment_type nvarchar(30),
    status          nvarchar(30),
    manager_id      nvarchar(30),
    weekly_hours    nvarchar(30)
);

-- جدول الإدارات الماستر
CREATE TABLE dbo.erp_departments (
    dept_code   nvarchar(30),
    dept_name   nvarchar(100),
    cost_centre nvarchar(30)
);


-- جدول التوزيعات 
CREATE TABLE dbo.operations_raw (
    distribution_id        nvarchar(30),
    distribution_date      nvarchar(30),
    donation_id            nvarchar(30),
    volunteer_id           nvarchar(30),
    governorate            nvarchar(50),
    center_name            nvarchar(200),
    beneficiary_households nvarchar(30),
    food_boxes             nvarchar(30)
);

-- تحميل ملف التبرعات
BULK INSERT dbo.donations_raw
FROM 'C:\Users\Public\FoodBank\finance_donations_2026.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a',
      CODEPAGE = '65001', TABLOCK);


-- تحميل ملف المتطوعين
BULK INSERT dbo.hr_raw
FROM 'C:\Users\Public\FoodBank\hr_volunteers_2026.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a',
      CODEPAGE = '65001', TABLOCK);
-- تحميل ملف الإدارات
BULK INSERT dbo.erp_departments
FROM 'C:\Users\Public\FoodBank\erp_departments.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a',
      CODEPAGE = '65001', TABLOCK);




-- تحميل ملف التوزيعات
BULK INSERT dbo.operations_raw
FROM 'C:\Users\Public\FoodBank\operations_distributions_2026.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a',
      CODEPAGE = '65001', TABLOCK);




-- فحص سريع أول صفوف من الجداول
SELECT TOP 5 donation_id, donor_name, amount_egp FROM dbo.donations_raw;
SELECT TOP 5 governorate, center_name FROM dbo.operations_raw;


-- عدد الصفوف في كل جدول
SELECT COUNT(*) AS donations FROM dbo.donations_raw;
SELECT COUNT(*) AS volunteers FROM dbo.hr_raw;
SELECT COUNT(*) AS distributions FROM dbo.operations_raw;
SELECT COUNT(*) AS departments FROM dbo.erp_departments;




-- تكرارات التبرعات
SELECT donation_id, COUNT(*) AS copies
FROM dbo.donations_raw
GROUP BY donation_id
HAVING COUNT(*) > 1
ORDER BY copies DESC;



-- تكرارات المتطوعين
SELECT employee_id, COUNT(*) AS copies
FROM dbo.hr_raw GROUP BY employee_id HAVING COUNT(*) > 1;

-- تكرارات التوزيعات
SELECT distribution_id, COUNT(*) AS copies
FROM dbo.operations_raw GROUP BY distribution_id HAVING COUNT(*) > 1;








-- تنظيف التبرعات في جدول  و ترقيم التكرارات
SELECT
    LTRIM(RTRIM(donation_id)) AS donation_id,
    COALESCE(
        TRY_CONVERT(date, LTRIM(RTRIM(donation_date)), 23),
        TRY_CONVERT(date, LTRIM(RTRIM(donation_date)), 103),
        TRY_CONVERT(date, LTRIM(RTRIM(donation_date)), 106)
    ) AS donation_date,
    CASE UPPER(LTRIM(RTRIM(donor_type)))
        WHEN 'INDIVIDUAL' THEN 'Individual'
        WHEN 'COMPANY'    THEN 'Company'
        WHEN 'SCHOOL'     THEN 'School'
        WHEN 'MOSQUE'     THEN 'Mosque'
        ELSE LTRIM(RTRIM(donor_type))
    END AS donor_type,
    NULLIF(LTRIM(RTRIM(donor_name)), '') AS donor_name,
    CASE UPPER(LTRIM(RTRIM(channel)))
        WHEN 'BANK TRANSFER' THEN 'Bank Transfer'
        WHEN 'CASH'          THEN 'Cash'
        WHEN 'ONLINE'        THEN 'Online'
        WHEN 'IN-KIND'       THEN 'In-Kind'
        ELSE LTRIM(RTRIM(channel))
    END AS channel,
    TRY_CAST(REPLACE(UPPER(LTRIM(RTRIM(amount_egp))), 'EGP', '')
             AS decimal(18,2)) AS amount_egp,
    NULLIF(LTRIM(RTRIM(recorded_by)), '') AS recorded_by,
    ROW_NUMBER() OVER (PARTITION BY LTRIM(RTRIM(donation_id)) ORDER BY (SELECT NULL)) AS rn
INTO dbo.donations_stage
FROM dbo.donations_raw;




-- تواريخ غير مقروءه
SELECT COUNT(*) AS bad_dates
FROM dbo.donations_stage
WHERE donation_date IS NULL;



-- مبالغ مش أرقام
SELECT COUNT(*) AS bad_amounts
FROM dbo.donations_stage
WHERE amount_egp IS NULL;





-- جدول التبرعات النهائي صف لكل تبرع، من غير مبالغ وهميه
SELECT donation_id, donation_date, donor_type, donor_name,
       channel, amount_egp, recorded_by
INTO dbo.donations
FROM dbo.donations_stage
WHERE rn = 1
  AND amount_egp > 0
  AND amount_egp < 1000000;



-- تأكيد عدد التبرعات وإجمالي المبلغ
  SELECT COUNT(*) AS rows_total, SUM(amount_egp) AS total_egp
FROM dbo.donations;







-- تنظيف المتطوعين و ربط الإدارة
SELECT
    LTRIM(RTRIM(h.employee_id)) AS employee_id,
    LTRIM(RTRIM(REPLACE(REPLACE(h.full_name, '  ', ' '), '  ', ' '))) AS full_name,
    LTRIM(RTRIM(h.dept_code)) AS dept_code,
    m.dept_name,
    m.cost_centre,
    CASE UPPER(LTRIM(RTRIM(h.job_title)))
        WHEN 'FIELD COORDINATOR' THEN 'Field Coordinator'
        WHEN 'DRIVER' THEN 'Driver'
        WHEN 'PACKER' THEN 'Packer'
        WHEN 'DATA ENTRY' THEN 'Data Entry'
        WHEN 'VOLUNTEER COORDINATOR' THEN 'Volunteer Coordinator'
        WHEN 'FINANCE ASSISTANT' THEN 'Finance Assistant'
        WHEN 'HR ASSISTANT' THEN 'HR Assistant'
        ELSE LTRIM(RTRIM(h.job_title))
    END AS job_title,
    COALESCE(
        TRY_CONVERT(date, LTRIM(RTRIM(h.hire_date)), 23),
        TRY_CONVERT(date, LTRIM(RTRIM(h.hire_date)), 103),
        TRY_CONVERT(date, LTRIM(RTRIM(h.hire_date)), 106)
    ) AS hire_date,
    CASE UPPER(LTRIM(RTRIM(h.employment_type)))
        WHEN 'VOLUNTEER' THEN 'Volunteer'
        WHEN 'PART-TIME' THEN 'Part-time'
        WHEN 'FULL-TIME' THEN 'Full-time'
        ELSE LTRIM(RTRIM(h.employment_type))
    END AS employment_type,
    CASE UPPER(LTRIM(RTRIM(h.status)))
        WHEN 'ACTIVE'   THEN 'Active'
        WHEN 'INACTIVE' THEN 'Inactive'
            ELSE LTRIM(RTRIM(h.status))
    END AS status,
    NULLIF(LTRIM(RTRIM(h.manager_id)), '') AS manager_id,
    TRY_CAST(NULLIF(LTRIM(RTRIM(h.weekly_hours)), '') AS int) AS weekly_hours,
    ROW_NUMBER() OVER (PARTITION BY LTRIM(RTRIM(h.employee_id))
                       ORDER BY (SELECT NULL)) AS rn
INTO dbo.volunteers_stage
FROM dbo.hr_raw h
LEFT JOIN dbo.erp_departments m
       ON m.dept_code = LTRIM(RTRIM(h.dept_code));


-- جدول المتطوعين النهائي صف لكل متطوع
SELECT employee_id, full_name, dept_code, dept_name, cost_centre, job_title,
       hire_date, employment_type, status, manager_id, weekly_hours
INTO dbo.volunteers
FROM dbo.volunteers_stage
WHERE rn = 1;






-- توزيع الحالات
SELECT status, COUNT(*) AS n FROM dbo.volunteers GROUP BY status;


-- إدارات مش موجودة في الماستر
SELECT dept_code, COUNT(*) AS n
FROM dbo.volunteers
WHERE dept_name IS NULL
GROUP BY dept_code;


drop table if exists
dbo.distributions_stage;

drop table if exists
dbo.distributions;




-- تنظيف التوزيعات و توحيد المحافظات عربي وإنجليزي
SELECT
    LTRIM(RTRIM(distribution_id)) AS distribution_id,
    COALESCE(
        TRY_CONVERT(date, LTRIM(RTRIM(distribution_date)), 23),
        TRY_CONVERT(date, LTRIM(RTRIM(distribution_date)), 103),
        TRY_CONVERT(date, LTRIM(RTRIM(distribution_date)), 106)
    ) AS distribution_date,
    NULLIF(LTRIM(RTRIM(donation_id)), '') AS donation_id,
    NULLIF(LTRIM(RTRIM(volunteer_id)), '') AS volunteer_id,
    CASE UPPER(LTRIM(RTRIM(governorate)))
        WHEN N'CAIRO'       THEN 'Cairo'
        WHEN N'القاهرة'      THEN 'Cairo'
        WHEN N'GIZA'        THEN 'Giza'
        WHEN N'الجيزة'       THEN 'Giza'
        WHEN N'ISMAILIA'    THEN 'Ismailia'
        WHEN N'الاسماعيلية'  THEN 'Ismailia'
        WHEN N'ALEXANDRIA'  THEN 'Alexandria'
        WHEN N'الاسكندرية'   THEN 'Alexandria'
        WHEN N'SHARQIA'     THEN 'Sharqia'
        WHEN N'الشرقية'      THEN 'Sharqia'
        WHEN N'DAKAHLIA'    THEN 'Dakahlia'
        WHEN N'QALYUBIA'    THEN 'Qalyubia'
        WHEN N'PORT SAID'   THEN 'Port Said'
        WHEN N'SUEZ'        THEN 'Suez'
        ELSE LTRIM(RTRIM(governorate))
    END AS governorate,
    NULLIF(LTRIM(RTRIM(center_name)), '') AS center_name,
    TRY_CAST(NULLIF(LTRIM(RTRIM(beneficiary_households)), '')
             AS int) AS beneficiary_households,
    TRY_CAST(NULLIF(LTRIM(RTRIM(food_boxes)), '') AS int) AS food_boxes,
    ROW_NUMBER() OVER (PARTITION BY LTRIM(RTRIM(distribution_id)) ORDER BY (SELECT NULL)) AS rn
INTO dbo.distributions_stage
FROM dbo.operations_raw;




-- جدول التوزيعات النهائي صف لكل توزيعة
SELECT distribution_id, distribution_date, donation_id, volunteer_id, governorate,
       center_name, beneficiary_households, food_boxes
INTO dbo.distributions
FROM dbo.distributions_stage
WHERE rn = 1;






-- عدد التوزيعات لكل محافظة
SELECT governorate, COUNT(*) AS n
FROM dbo.distributions
GROUP BY governorate
ORDER BY n DESC;



-- إجمالي الصفوف والكراتين والأسر
SELECT COUNT(*) AS rows_total,
       SUM(food_boxes) AS boxes,
       SUM(beneficiary_households) AS households
FROM dbo.distributions;








-- مسح الجداول الوسيطة
DROP TABLE dbo.donations_stage;
DROP TABLE dbo.volunteers_stage;
DROP TABLE dbo.distributions_stage;






-- ملخص المحافظات كراتين وأسر
SELECT governorate,
       COUNT(*) AS distributions,
       SUM(food_boxes) AS boxes,
       SUM(beneficiary_households) AS households
FROM dbo.distributions
GROUP BY governorate
ORDER BY boxes DESC;







-- الكراتين لكل شهر
SELECT MONTH(distribution_date) AS month_no,
       DATENAME(month, distribution_date) AS month_name,
       SUM(food_boxes) AS boxes
FROM dbo.distributions
GROUP BY MONTH(distribution_date), DATENAME(month, distribution_date)
ORDER BY month_no;









-- الكراتين حسب نوع المتبرع
SELECT dn.donor_type,
       COUNT(*) AS distributions,
       SUM(d.food_boxes) AS boxes
FROM dbo.distributions d
INNER JOIN dbo.donations dn ON dn.donation_id = d.donation_id
GROUP BY dn.donor_type
ORDER BY boxes DESC;





-- تكلفة الكرتونة الجنيه ÷ الكراتين
SELECT (SELECT SUM(amount_egp) FROM dbo.donations) AS total_egp,
       (SELECT SUM(food_boxes) FROM dbo.distributions) AS total_boxes,
       (SELECT SUM(amount_egp) FROM dbo.donations)
         / (SELECT SUM(food_boxes) FROM dbo.distributions) AS cost_per_box;










-- توزيعات من غير تبرع 
SELECT COUNT(*) AS distributions_without_donation
FROM dbo.distributions d
LEFT JOIN dbo.donations dn ON dn.donation_id = d.donation_id
WHERE dn.donation_id IS NULL;







-- المتطوعين النشطين و أعلى ٨ بالكراتين
SELECT COUNT(*) AS active_volunteers FROM dbo.volunteers WHERE status = 'Active';
SELECT TOP 8 v.full_name, SUM(d.food_boxes) AS boxes
FROM dbo.distributions d
INNER JOIN dbo.volunteers v ON v.employee_id = d.volunteer_id
GROUP BY v.full_name
ORDER BY boxes DESC;





-- جدول كل توزيعة و تبرعها و متطوعها
SELECT
    d.distribution_id,
    d.distribution_date,
    MONTH(d.distribution_date) AS month_no,
    DATENAME(month, d.distribution_date) AS month_name,
    d.governorate,
    d.center_name,
    dn.donor_type,
    dn.channel,
    v.full_name AS volunteer,
    v.job_title AS role,
    d.food_boxes,
    d.beneficiary_households
FROM dbo.distributions d
LEFT JOIN dbo.donations dn ON dn.donation_id = d.donation_id
LEFT JOIN dbo.volunteers v ON v.employee_id = d.volunteer_id
ORDER BY d.distribution_date;


-- مراجعة جميع الارقام 
SELECT
  (SELECT COUNT(*) FROM dbo.donations) AS donations,
  (SELECT COUNT(*) FROM dbo.volunteers) AS volunteers,
  (SELECT COUNT(*) FROM dbo.distributions) AS distributions,
  (SELECT SUM(amount_egp) FROM dbo.donations) AS total_egp,
  (SELECT SUM(food_boxes) FROM dbo.distributions) AS total_boxes,
  (SELECT SUM(beneficiary_households) FROM dbo.distributions) AS total_households,
  CAST((SELECT SUM(amount_egp) FROM dbo.donations)
       / (SELECT SUM(food_boxes) FROM dbo.distributions) AS decimal(12,2)) AS cost_per_box;




-- اجمال التبرعات و المتطوعين و التوزيعات وكام صف ناقص فيه بيانات


       SELECT
    (SELECT COUNT(*) FROM dbo.donations) AS donations,
    (SELECT COUNT(*) FROM dbo.volunteers) AS volunteers,
    (SELECT COUNT(*) FROM dbo.distributions) AS distributions,
    (SELECT COUNT(*) FROM dbo.donations
      WHERE donor_name IS NULL) AS no_donor_name,
    (SELECT COUNT(*) FROM dbo.volunteers
      WHERE dept_code IS NULL) AS no_office,
    (SELECT COUNT(*) FROM dbo.volunteers
      WHERE weekly_hours IS NULL) AS no_hours,
    (SELECT COUNT(*) FROM dbo.distributions
      WHERE food_boxes IS NULL) AS no_boxes,
    (SELECT COUNT(*) FROM dbo.distributions
      WHERE beneficiary_households IS NULL) AS no_households;



--توزيعات مربوطه بتبرع مش موجود و توزيعات مربوطه بمتطوع مش موجود 

   SELECT
  (SELECT COUNT(*) FROM dbo.distributions d
     LEFT JOIN dbo.donations dn ON dn.donation_id = d.donation_id
   WHERE dn.donation_id IS NULL) AS no_donation,
  (SELECT COUNT(*) FROM dbo.distributions d
     LEFT JOIN dbo.volunteers v ON v.employee_id = d.volunteer_id
   WHERE v.employee_id IS NULL) AS no_volunteer;



   --  نسبة الفلوس اللي وراها توزيع فعلي
   SELECT
    SUM(dn.amount_egp) AS linked_egp,
    (SELECT SUM(amount_egp) FROM dbo.donations) AS total_egp,
    CAST(SUM(dn.amount_egp) * 100.0
         / (SELECT SUM(amount_egp) FROM dbo.donations) AS decimal(5,1)) AS pct
FROM dbo.donations dn
WHERE EXISTS (SELECT 1 FROM dbo.distributions d
              WHERE d.donation_id = dn.donation_id);


