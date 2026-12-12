/* 
   
   
HOSPITAL READMISSION RISK ANALYSIS 
Data: UCI Diabetes 130-US Hospitals, 1999-2008

 */

--create database hospitalreadmissions
--USE hospitalreadmissions;


---------- 1. DATA QUALITY CHECKS ---------- 

SELECT COUNT(*) AS encounters, COUNT(DISTINCT patient_nbr) AS patients
FROM dbo.diabetic_data_raw;



SELECT
    CAST(100.0 * SUM(CASE WHEN ISNULL(CAST(weight AS NVARCHAR(50)), '?') = '?' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,1)) AS pct_missing_weight,
    CAST(100.0 * SUM(CASE WHEN ISNULL(payer_code, '?') = '?' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,1)) AS pct_missing_payer,
    CAST(100.0 * SUM(CASE WHEN ISNULL(medical_specialty, '?') = '?' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,1)) AS pct_missing_specialty
FROM dbo.diabetic_data_raw;

--  weight 96.9, payer 39.6, specialty 49.1



-- Patients with repeat encounters (why we de-duplicate)
SELECT TOP 10 patient_nbr, COUNT(*) AS encounter_count
FROM dbo.diabetic_data_raw
GROUP BY patient_nbr
HAVING COUNT(*) > 1
ORDER BY encounter_count DESC;
GO

---------- LOOKUP TABLES ---------- 

CREATE TABLE dbo.dim_admission_type (admission_type_id INT PRIMARY KEY, description NVARCHAR(150) NOT NULL);
INSERT INTO dbo.dim_admission_type VALUES
    (1, 'Emergency'),
    (2, 'Urgent'),
    (3, 'Elective'),
    (4, 'Newborn'),
    (5, 'Not Available'),
    (6, 'Not Available'),
    (7, 'Trauma Center'),
    (8, 'Not Mapped');



CREATE TABLE dbo.dim_discharge (discharge_disposition_id INT PRIMARY KEY, description NVARCHAR(150) NOT NULL);
INSERT INTO dbo.dim_discharge VALUES
    (1, 'Discharged to home'),
    (2, 'Discharged/transferred to another short term hospital'),
    (3, 'Discharged/transferred to SNF'),
    (4, 'Discharged/transferred to ICF'),
    (5, 'Discharged/transferred to another type of inpatient care institution'),
    (6, 'Discharged/transferred to home with home health service'),
    (7, 'Left AMA'),
    (8, 'Discharged/transferred to home under care of Home IV provider'),
    (9, 'Admitted as an inpatient to this hospital'),
    (10,'Neonate discharged to another hospital for neonatal aftercare'),
    (11, 'Expired'),
    (12, 'Still patient or expected to return for outpatient services'),
    (13, 'Hospice / home'),
    (14, 'Hospice / medical facility'),
    (15, 'Discharged/transferred within this institution to Medicare approved swing bed'),
    (16, 'Discharged/transferred/referred another institution for outpatient services'),
    (17, 'Discharged/transferred/referred to this institution for outpatient services'),
    (18, 'Not Available'),
    (19, 'Expired at home. Medicaid only, hospice.'),
    (20, 'Expired in a medical facility. Medicaid only, hospice.'),
    (21, 'Expired, place unknown. Medicaid only, hospice.'),
    (22, 'Discharged/transferred to another rehab fac including rehab units of a hospital.'),
    (23, 'Discharged/transferred to a long term care hospital.'),
    (24, 'Discharged/transferred to a nursing facility certified under Medicaid but not certified under Medicare.'),
    (25, 'Not Mapped'),
    (26, 'Unknown/Invalid'),
    (27, 'Discharged/transferred to a federal health care facility.'),
    (28, 'Discharged/transferred/referred to a psychiatric hospital of psychiatric distinct part unit of a hospital'),
    (29, 'Discharged/transferred to a Critical Access Hospital (CAH).'),
    (30, 'Discharged/transferred to another Type of Health Care Institution not Defined Elsewhere');



CREATE TABLE dbo.dim_admission_source (admission_source_id INT PRIMARY KEY, description NVARCHAR(150) NOT NULL);
INSERT INTO dbo.dim_admission_source VALUES
    (1, 'Physician Referral'),
    (2, 'Clinic Referral'),
    (3, 'HMO Referral'),
    (4, 'Transfer from a hospital'),
    (5, 'Transfer from a Skilled Nursing Facility (SNF)'),
    (6, 'Transfer from another health care facility'),
    (7, 'Emergency Room'),
    (8, 'Court/Law Enforcement'),
    (9, 'Not Available'),
    (10, 'Transfer from critial access hospital'),
    (11, 'Normal Delivery'),
    (12, 'Premature Delivery'),
    (13, 'Sick Baby'),
    (14, 'Extramural Birth'),
    (15, 'Not Available'),
    (17, 'Not Available'),
    (18, 'Transfer From Another Home Health Agency'),
    (19, 'Readmission to Same Home Health Agency'),
    (20, 'Not Mapped'),
    (21, 'Unknown/Invalid'),
    (22, 'Transfer from hospital inpt/same fac reslt in a sep claim'),
    (23, 'Born inside this hospital'),
    (24, 'Born outside this hospital'),
    (25, 'Transfer from Ambulatory Surgery Center'),
    (26, 'Transfer from Hospice');


/* ---------- CLEAN ANALYSIS VIEW (load this into Power BI) ----------
   - One encounter per patient (lowest encounter_id as the first visit)
   - Removes deaths and hospice discharges (they cannot be readmitted as usual)
   - weight is left out because ~97% entries are missing                      */




CREATE VIEW dbo.vw_readmission AS

WITH ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY patient_nbr ORDER BY CAST(encounter_id AS BIGINT)) AS rn
    FROM dbo.diabetic_data_raw
),


typed AS (
    SELECT
        encounter_id, patient_nbr,

        ISNULL(NULLIF(race, '?'), 'Unknown')  AS race, gender,

        TRY_CAST(SUBSTRING(age, 2, CHARINDEX('-', age) - 2) AS INT) AS age_from,
        TRY_CAST(admission_type_id AS INT)  AS admission_type_id,
        TRY_CAST(discharge_disposition_id AS INT) AS discharge_disposition_id,
        TRY_CAST(admission_source_id AS INT) AS admission_source_id,
        TRY_CAST(time_in_hospital AS INT) AS time_in_hospital,
        TRY_CAST(num_lab_procedures AS INT) AS num_lab_procedures,
        TRY_CAST(num_medications AS INT) AS num_medications,
        TRY_CAST(number_diagnoses AS INT) AS number_diagnoses,
        TRY_CAST(number_inpatient AS INT) AS number_inpatient,
        TRY_CAST(number_emergency AS INT) AS number_emergency,
        TRY_CAST(number_outpatient AS INT) AS number_outpatient,
        ISNULL(NULLIF(medical_specialty, '?'), 'Unknown') AS medical_specialty,
        NULLIF(CAST(diag_1 AS NVARCHAR(10)), '?') AS diag_1,

        [change] AS med_change,

        diabetesMed,insulin,A1Cresult,readmitted
    FROM ranked
    WHERE rn = 1
),


coded AS (
    SELECT *, TRY_CAST(LEFT(diag_1, CHARINDEX('.', diag_1 + '.') - 1) AS INT) AS icd
    FROM typed
    WHERE discharge_disposition_id NOT IN (11, 13, 14, 19, 20, 21)
)

SELECT
    c.encounter_id, c.patient_nbr, c.race, c.gender,

    CONCAT(c.age_from, '-', c.age_from + 9) AS age_group,
    c.age_from + 5  AS age_midpoint, ISNULL(t.description, 'Unknown') AS admission_type,
    
    ISNULL(s.description, 'Unknown') AS admission_source, ISNULL(d.description, 'Unknown') AS discharge_disposition,
    CASE
        WHEN c.discharge_disposition_id = 1            THEN 'Home'
        WHEN c.discharge_disposition_id IN (6, 8)      THEN 'Home with care'
        WHEN c.discharge_disposition_id IN (3, 4, 24)  THEN 'Nursing facility'
        WHEN c.discharge_disposition_id = 22           THEN 'Rehab'
        WHEN c.discharge_disposition_id = 2            THEN 'Short-term hospital'
        WHEN c.discharge_disposition_id IN (18, 25, 26) THEN 'Unknown'
        ELSE 'Other'
    END AS discharge_group, c.medical_specialty,
    CASE
        WHEN c.diag_1 IS NULL                              THEN 'Unknown'
        WHEN c.diag_1 LIKE '250%'                          THEN 'Diabetes'
        WHEN c.icd BETWEEN 390 AND 459 OR c.icd = 785      THEN 'Circulatory'
        WHEN c.icd BETWEEN 460 AND 519 OR c.icd = 786      THEN 'Respiratory'
        WHEN c.icd BETWEEN 520 AND 579 OR c.icd = 787      THEN 'Digestive'
        WHEN c.icd BETWEEN 580 AND 629 OR c.icd = 788      THEN 'Genitourinary'
        WHEN c.icd BETWEEN 800 AND 999                     THEN 'Injury'
        WHEN c.icd BETWEEN 710 AND 739                     THEN 'Musculoskeletal'
        WHEN c.icd BETWEEN 140 AND 239                     THEN 'Neoplasms'
        ELSE 'Other'
    END AS diagnosis_category,
    c.time_in_hospital,c.num_lab_procedures,c.num_medications,c.number_diagnoses,c.number_inpatient,
    c.number_emergency,c.number_outpatient,
    CASE WHEN c.num_medications <= 10 THEN 'Low'
         WHEN c.num_medications <= 20 THEN 'Medium'
         ELSE 'High' END AS medication_tier,
    CASE WHEN c.num_medications <= 10 THEN 1
         WHEN c.num_medications <= 20 THEN 2
         ELSE 3 END AS medication_sort,
    CASE WHEN c.number_diagnoses <= 5 THEN 'Low'
         WHEN c.number_diagnoses <= 9 THEN 'Moderate'
         ELSE 'High' END AS complexity_tier,
    CASE WHEN c.number_diagnoses <= 5 THEN 1
         WHEN c.number_diagnoses <= 9 THEN 2
         ELSE 3 END AS complexity_sort,



    CASE WHEN c.number_inpatient = 0 THEN 'Low (0 prior)'
         WHEN c.number_inpatient = 1 THEN 'Medium (1 prior)'
         WHEN c.number_inpatient = 2 THEN 'High (2 prior)'
         ELSE 'Very high (3+ prior)' END AS risk_tier,
    CASE WHEN c.number_inpatient >= 3 THEN 4
         ELSE c.number_inpatient + 1 END AS risk_sort,
    CASE WHEN c.med_change = 'Ch' THEN 'Changed' ELSE 'Not changed' END AS medication_change,

    c.diabetesMed AS diabetes_med, c.insulin,

    CASE WHEN ISNULL(c.A1Cresult, 'None') IN ('None', '') THEN 'Not tested'
         ELSE c.A1Cresult END AS a1c_result,
    CASE WHEN ISNULL(c.A1Cresult, 'None') IN ('None', '') THEN 0 ELSE 1 END AS a1c_tested,
    c.readmitted,
    CASE WHEN c.readmitted = '<30' THEN 1 ELSE 0 END AS is_readmitted_30
FROM coded c
LEFT JOIN dbo.dim_admission_type   t ON t.admission_type_id = c.admission_type_id
LEFT JOIN dbo.dim_admission_source s ON s.admission_source_id = c.admission_source_id
LEFT JOIN dbo.dim_discharge        d ON d.discharge_disposition_id = c.discharge_disposition_id;

 

----------EXPLORATORY ANALYSIS----------
-- Headline. Expected: 69,973 patients, 6,277 readmitted, 8.97%
SELECT COUNT(*) AS patients,
       SUM(is_readmitted_30) AS readmitted_30,
       CAST(100.0 * SUM(is_readmitted_30) / COUNT(*) AS DECIMAL(5,2)) AS rate_pct
FROM dbo.vw_readmission;

SELECT age_group, COUNT(*) AS patients,
       CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,1)) AS rate_pct
FROM dbo.vw_readmission
GROUP BY age_group, age_midpoint
ORDER BY age_midpoint;

SELECT admission_type, COUNT(*) AS patients,
       CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,1)) AS rate_pct
FROM dbo.vw_readmission
GROUP BY admission_type
ORDER BY rate_pct DESC;



----------ADVANCED TECHNIQUES----------
-- RANK: heaviest medication load within each age group (top 5 ranks)


WITH ranked_meds AS (
    SELECT encounter_id, age_group, age_midpoint, num_medications,
           RANK() OVER (PARTITION BY age_midpoint ORDER BY num_medications DESC) AS med_rank
    FROM dbo.vw_readmission
)
SELECT encounter_id, age_group, num_medications, med_rank
FROM ranked_meds
WHERE med_rank <= 5
ORDER BY age_midpoint, med_rank;




-- NTILE: quartiles by prior inpatient visits.
-- Most patients have 0 visits, so quartiles 2-4 are largely ties.
WITH q AS (
    SELECT is_readmitted_30,
           NTILE(4) OVER (ORDER BY number_inpatient DESC, encounter_id) AS risk_quartile
    FROM dbo.vw_readmission
)
SELECT risk_quartile, COUNT(*) AS patients, CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,1)) AS rate_pct
FROM q
GROUP BY risk_quartile
ORDER BY risk_quartile;



-- Diagnosis categories above the overall average
SELECT diagnosis_category, COUNT(*) AS patients,
       CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,2)) AS rate_pct
FROM dbo.vw_readmission
WHERE diagnosis_category <> 'Unknown'
GROUP BY diagnosis_category
HAVING AVG(1.0 * is_readmitted_30) > (SELECT AVG(1.0 * is_readmitted_30) FROM dbo.vw_readmission)
ORDER BY rate_pct DESC;





-------------------------------------------KEY FINDINGS-------------------------------------------------


-- F1. Prior inpatient visits
SELECT risk_tier, COUNT(*) AS patients,
       CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,1)) AS rate_pct
FROM dbo.vw_readmission
GROUP BY risk_tier, risk_sort
ORDER BY risk_sort;



-- F2. Discharge destination (groups over 100 patients)
SELECT discharge_disposition, COUNT(*) AS patients,
       CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,1)) AS rate_pct
FROM dbo.vw_readmission
GROUP BY discharge_disposition
HAVING COUNT(*) > 100
ORDER BY rate_pct DESC;



-- F3. Medication change
SELECT medication_change, COUNT(*) AS patients,
       CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,1)) AS rate_pct
FROM dbo.vw_readmission
GROUP BY medication_change;




-- F4. A1C testing
SELECT a1c_result, COUNT(*) AS patients,
       CAST(100.0 * AVG(1.0 * is_readmitted_30) AS DECIMAL(5,1)) AS rate_pct
FROM dbo.vw_readmission
GROUP BY a1c_result
ORDER BY rate_pct DESC;
