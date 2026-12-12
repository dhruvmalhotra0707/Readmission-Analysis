***Hospital Readmission Risk Analysis***

**Business problem**
Unplanned readmissions within 30 days are costly, and U.S. hospitals can be penalised for high readmission rates in certain conditions. This project uses 10 years of diabetic patient encounters from 130 U.S. hospitals to find which patients and care patterns are linked to higher readmission, so care teams can focus follow-up.



**Data and tools**

*Dataset:* [Diabetes 130-US Hospitals, 1999-2008](https://archive.ics.uci.edu/dataset/296/diabetes+130-us+hospitals+for+years+1999-2008) (UCI, CC BY 4.0),                  101,766 encounters
*Tools:* SQL Server (SSMS), Power BI
*SQL techniques:* CTEs, views, ROW_NUMBER, RANK, NTILE, CASE-based tiering, subquery in HAVING, lookup joins

*Method*
1. Treated `?` as missing and left out `weight` (about 97% missing).
2. Kept one encounter per patient (lowest encounter ID) to avoid repeat-patient bias.
3. Removed patients who died or were discharged to hospice, leaving **69,973 patients**.
4. Built one analysis view that feeds both the SQL findings and the Power BI dashboard.

*Findings*

1.Overall 30-day readmission rate: **8.97%** (6,277 patients).

2. **Prior inpatient visits are the strongest signal found:** 8.1% with none, 12.9% with one, 18.5% with two, 26.5% with three or more.
   
3. **Discharge destination matters:** 6.9% for home, 13.4% for skilled nursing, 20.6% for other inpatient care and 26.3% for rehab. Destination also reflects how ill patients are, and some transfers may be planned.
   
4. **Injury (10.8%) and circulatory (9.7%) diagnoses** have the highest rates. Diabetes (9.1%) is close to average.
   
5. **A1C was tested in only 18.4% of patients.** Tested patients were readmitted less (8.4% vs 9.1%). Patients with a medication change were readmitted slightly more (9.4% vs 8.6%).

These are associations, not proof of cause.

**Recommendations**
- Flag patients with 2+ prior admissions for follow-up. They are 3.4% of patients and 8.2% of readmissions, so this is a starting list and will not catch most    cases.
- Review handovers to rehab, inpatient and nursing facilities.
- Look at why A1C testing is uncommon, and test whether more testing improves outcomes.

