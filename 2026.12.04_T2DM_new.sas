

/*SECTION 0: SETTINGS AND CODELISTS*/

*project folder, study period and lookback in days for CVD, CKD codes and complications (36500 = whole history);
%let project = F:\Users\Panke001\T2DM_aurum_sept2026;
%let study_start = '01JAN2013'd;
%let study_end = '31DEC2025'd;
%let dx_lookback = 36500;

*library references;
libname raw "F:\Users\Panke001\T2DM_aurum_sept2026\1_Raw_data";
libname sas "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\2.2_SAS";
libname codes "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\2.1_Codelists";
libname out "F:\Users\Panke001\T2DM_aurum_sept2026\4_Output";

*compress saved tables and show memory use in the log;
options compress=yes fullstimer;

*empty flowchart table, filled after every selection step;
proc SQL;
	create table sas.flowchart (step char(120), patients num);
quit;

*import medical codes from Excel;
proc import out=codes.medical_codes 
            datafile= "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\2.1_Codelists\CPRD_Aurum_codelist_Monika.xlsx" 
            dbms=excel replace;
     range="CPRD_Aurum_codes$"; 
     getnames=yes;
     mixed=no;
     scantext=yes;
     usedate=yes;
     scantime=yes;
run;

*import albuminuria codes;
data codes.albuminuria;
	informat MedcodeId $19.;
	informat OriginalReadCode $30.;
	informat CleansedReadCode $7.;
	informat SnomedCTConceptId 30.;
	informat SnomedCTDescriptionId 30.;
	infile "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\2.1_Codelists\albuminuria_codebrowser.txt" dsd dlm='09'x firstobs=2 truncover;
	input MedcodeId $ Observations OriginalReadCode $ CleansedReadCode $ Term : $150.
	SnomedCTConceptId SnomedCTDescriptionId EmisCodeCategoryId;
	format SnomedCTConceptId 30.0;
	format SnomedCTDescriptionId 30.0;
run;

*import eGFR codes and drop the empty last line;
data codes.egfr_codes;
	informat MedcodeId $19.;
	informat OriginalReadCode $30.;
	informat CleansedReadCode $7.;
	informat SnomedCTConceptId 30.;
	informat SnomedCTDescriptionId 30.;
	infile "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\2.1_Codelists\egfr_codes.txt" dsd dlm='09'x firstobs=2 truncover;
	input MedcodeId $ Observations OriginalReadCode $ CleansedReadCode $ Term : $200.
	SnomedCTConceptId SnomedCTDescriptionId EmisCodeCategoryId;
	format SnomedCTConceptId 30.0;
	format SnomedCTDescriptionId 30.0;
	if MedcodeId ne '';
run;

*check that there are 15 eGFR codes;
proc print data=codes.egfr_codes;
	var MedcodeId Term;
run;

*import HbA1c codes, drop the empty last line, targets, test request, total haemoglobin and HbA1 (not HbA1c);
data codes.hba1c_codes;
	informat MedcodeId $19.;
	informat OriginalReadCode $30.;
	informat CleansedReadCode $7.;
	informat SnomedCTConceptId 30.;
	informat SnomedCTDescriptionId 30.;
	infile "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\2.1_Codelists\HbA1c_codelist_new.txt" dsd dlm='09'x firstobs=2 truncover;
	input MedcodeId $ Observations OriginalReadCode $ CleansedReadCode $ Term : $250.
	SnomedCTConceptId SnomedCTDescriptionId EmisCodeCategoryId;
	format SnomedCTConceptId 30.0;
	format SnomedCTDescriptionId 30.0;
	if MedcodeId ne '';
	if MedcodeId in ('2160141012', '1753211000006115', '109871000006113',
	                 '3113141000006117', '451418011', '2154205011') then delete;
run;

*check that there are 28 HbA1c codes;
proc print data=codes.hba1c_codes;
	var MedcodeId Term;
run;

*import UACR codes, drop the empty last line and the semi-quantitative test strip code;
data codes.uacr_codes;
	informat MedcodeId $19.;
	informat OriginalReadCode $30.;
	informat CleansedReadCode $7.;
	informat SnomedCTConceptId 30.;
	informat SnomedCTDescriptionId 30.;
	infile "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\2.1_Codelists\uacr_codes.txt" dsd dlm='09'x firstobs=2 truncover;
	input MedcodeId $ Observations OriginalReadCode $ CleansedReadCode $ Term : $250.
	SnomedCTConceptId SnomedCTDescriptionId EmisCodeCategoryId;
	format SnomedCTConceptId 30.0;
	format SnomedCTDescriptionId 30.0;
	if MedcodeId ne '';
	if MedcodeId = '14357931000006118' then delete;
run;

*check that there are 5 UACR codes;
proc print data=codes.uacr_codes;
	var MedcodeId Term;
run;

*list of codelist medcodes, each code once;
proc SQL;
	create table codes.dx_medcodes as
	select distinct medcodeid
	from codes.medical_codes;
quit;

*all antidiabetic product codes (ATC A10);
proc SQL;
	create table codes.atc10 as
	select distinct prodcodeid
	from codes.product_aurum_atc
	where atc like 'A10%';
quit;

*antidiabetics studied in this study;
proc SQL;
	create table codes.studied_ad as
	select *
	from codes.prodcodes
	where disease_condition like 'Diabetes';
quit;

*all antidiabetics = A10 codes + studied codes;
proc SQL;
	create table codes.ad_codes as
	select prodcodeid from codes.atc10
	union
	select prodcodeid from codes.studied_ad;
quit;

*all product codes needed from the drug issue files (antidiabetics + concomitant medication);
proc SQL;
	create table codes.rx_codes as
	select prodcodeid from codes.ad_codes
	union
	select prodcodeid from codes.prodcodes;
quit;




/*SECTION 1: PATIENT DATA*/

*combine the patient files, only acceptable patients;
data patient_all;
	set raw.patient_t2dm_monika1  raw.patient_t2dm_monika2
		raw.patient_t2dm_monika3  raw.patient_t2dm_monika4
		raw.patient_t2dm_monika5  raw.patient_t2dm_monika6
		raw.patient_t2dm_monika7  raw.patient_t2dm_monika8
		raw.patient_t2dm_monika9  raw.patient_t2dm_monika10;
	where acceptable = 1;
	keep patid pracid gender yob regstartdate regenddate cprd_ddate;
run;

*combine the practice files;
data practice_all;
	set raw.practice_t2dm_monika1  raw.practice_t2dm_monika2
		raw.practice_t2dm_monika3  raw.practice_t2dm_monika4
		raw.practice_t2dm_monika5  raw.practice_t2dm_monika6
		raw.practice_t2dm_monika7  raw.practice_t2dm_monika8
		raw.practice_t2dm_monika9  raw.practice_t2dm_monika10;
	keep pracid lcd;
run;

*keep each practice once;
proc sort data=practice_all nodupkey;
	by pracid;
run;

*add the last collection date of the practice to each patient;
proc SQL;
	create table patients as
	select a.patid, a.pracid, a.gender, a.yob,
		   a.regstartdate, a.regenddate, a.cprd_ddate, b.lcd
	from patient_all as a
	inner join practice_all as b
	on a.pracid = b.pracid;
quit;

*last date with data = earliest of end of registration, death and last collection;
data sas.patients;
	set patients;
	last_date = min(regenddate, cprd_ddate, lcd);
	format last_date DDMMYY10.;
run;

*check for duplicate patients;
proc freq data=sas.patients;
	tables patid / out=freqcounts noprint;
run;
proc freq data=freqcounts;
	tables count;
run;

* clean up!;
proc delete data=patient_all; run;
proc delete data=practice_all; run;
proc delete data=patients; run;
proc delete data=freqcounts; run;




/*SECTION 2: DIAGNOSES FROM THE OBSERVATION FILES*/

*macro: reads the 10 observation files one at a time, keeps codelist records and adds them to obs_dx;
*the loop stops with an error message if a file was not processed;
%macro extract_dx;
	%do i = 1 %to 10;
		proc SQL;
			create table piece as
			select patid, medcodeid, obsdate
			from raw.observation_t2dm_monika&i
			where medcodeid in (select medcodeid from codes.dx_medcodes)
				  and obsdate is not null;
		quit;

		%if not %sysfunc(exist(piece)) %then %do;
			%put ERROR: observation file &i was not processed - the loop is stopped.;
			%return;
		%end;

		proc append base=obs_dx data=piece; run;
		proc delete data=piece; run;
	%end;
%mend;

*delete leftovers from an earlier run (a WARNING that the file does not exist is fine);
proc delete data=obs_dx; run;

*run the macro;
%extract_dx;

*add the diagnosis name to each record;
proc SQL;
	create table sas.obs_dx_all as
	select a.patid, a.medcodeid, a.obsdate, b.diagnosis
	from obs_dx as a
	inner join codes.medical_codes as b
	on a.medcodeid = b.medcodeid;
quit;

*check which diagnoses were found;
proc freq data=sas.obs_dx_all;
	tables diagnosis;
run;

* clean up!;
proc delete data=obs_dx; run;

*check if everything is okay;
*number of rows and columns;
proc contents data=sas.obs_dx_all; run;

*first 20 rows;
proc print data=sas.obs_dx_all (obs=20); run;




/*SECTION 3: PATIENTS WITH TYPE 2 DIABETES ONLY*/

*first type 2 diabetes record for each patient = diagnosis date;
proc SQL;
	create table t2d_first as
	select patid, min(obsdate) as diagn_date format=DDMMYY10.
	from sas.obs_dx_all
	where diagnosis like 'Diabetes type 2'
	group by patid;
quit;

*add patient data (only acceptable patients are in sas.patients);
proc SQL;
	create table sas.t2d_patients as
	select a.patid, a.diagn_date, b.pracid, b.gender, b.yob,
		   b.regstartdate, b.last_date
	from t2d_first as a
	inner join sas.patients as b
	on a.patid = b.patid;
quit;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'Acceptable patients with a type 2 diabetes code', count(distinct patid)
	from sas.t2d_patients;
quit;

*patients with type 1 or secondary diabetes recorded at any time;
proc SQL;
	create table other_diabetes as
	select distinct patid
	from sas.obs_dx_all
	where diagnosis like '%Diabetes type 1%' or diagnosis like '%Secondary diabetes%';
quit;

*remove these patients;
proc SQL;
	create table sas.t2d_only as
	select *
	from sas.t2d_patients
	where patid not in (select patid from other_diabetes);
quit;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'No type 1 or secondary diabetes ever recorded', count(distinct patid)
	from sas.t2d_only;
quit;

*check the flowchart so far;
proc print data=sas.flowchart noobs; run;

* clean up!;
proc delete data=t2d_first; run;
proc delete data=other_diabetes; run;




/*SECTION 4: NUMBER OF T2D PATIENTS PER YEAR*/

*one row per patient per year in which they had the diagnosis, were registered and were 18 or older;
data all_years;
	set sas.t2d_only;
	do year = 2013 to 2025;
		if diagn_date <= mdy(12, 31, year)
		   and regstartdate <= mdy(12, 31, year)
		   and last_date >= mdy(1, 1, year)
		   and year - yob >= 18
		then output;
	end;
	keep patid year;
run;

*count the patients per year and save the table;
proc freq data=all_years;
	tables year / nocum nopercent out=out.t2d_patients_per_year;
	title "Number of registered adult patients with type 2 diabetes per year, 2013-2025";
run;
title;

*save the table as a text file;
proc export data=out.t2d_patients_per_year
	outfile="F:\Users\Panke001\T2DM_aurum_sept2026\4_Output\t2d_patients_per_year.txt"
	dbms=dlm
	replace;
	delimiter='09'x;
run;

* clean up!;
proc delete data=all_years; run;




/*SECTION 5: PRESCRIPTIONS FROM THE DRUG ISSUE FILES*/

*macro: reads the 10 drug issue files one at a time, keeps antidiabetic and concomitant prescriptions of T2D-only patients;
*the loop stops with an error message if a file was not processed;
%macro extract_rx;
	%do i = 1 %to 10;
		proc SQL;
			create table piece as
			select patid, prodcodeid, issuedate
			from raw.Drugissue_t2dm_monika&i
			where prodcodeid in (select prodcodeid from codes.rx_codes)
				  and patid in (select patid from sas.t2d_only)
				  and issuedate is not null;
		quit;

		%if not %sysfunc(exist(piece)) %then %do;
			%put ERROR: drug issue file &i was not processed - the loop is stopped.;
			%return;
		%end;

		proc append base=sas.rx_t2d data=piece; run;
		proc delete data=piece; run;
	%end;
%mend;

*delete leftovers from an earlier run (a WARNING that the file does not exist is fine);
proc delete data=sas.rx_t2d; run;

*run the macro;
%extract_rx;

*check the number of rows and patients;
proc SQL;
	select count(*) as prescriptions, count(distinct patid) as patients
	from sas.rx_t2d;
quit;




/*SECTION 6: INDEX DATE*/

*index date = first ever antidiabetic prescription;
proc SQL;
	create table first_ad as
	select patid, min(issuedate) as indexdate format=DDMMYY10.
	from sas.rx_t2d
	where prodcodeid in (select prodcodeid from codes.ad_codes)
	group by patid;
quit;

*keep patients whose first antidiabetic was in the study period;
proc SQL;
	create table initiators as
	select a.*, b.indexdate
	from sas.t2d_only as a
	inner join first_ad as b
	on a.patid = b.patid
	where b.indexdate between &study_start and &study_end;
quit;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'First antidiabetic prescription in 2013-2025', count(distinct patid)
	from initiators;
quit;

* clean up!;
proc delete data=first_ad; run;




/*SECTION 7: ENOUGH DATA*/

*at least 365 days registered before index and 90 days of data after index;
data enough_data;
	set initiators;
	if indexdate - regstartdate >= 365 and last_date - indexdate >= 90;
run;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'At least 365 days of data before and 90 days after index', count(distinct patid)
	from enough_data;
quit;




/*SECTION 8: DIAGNOSIS BEFORE PRESCRIPTION*/

*T2D diagnosis on or before index date;
data diagn_before_ad;
	set enough_data;
	if diagn_date <= indexdate;
run;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'T2D diagnosis on or before index date', count(distinct patid)
	from diagn_before_ad;
quit;




/*SECTION 9: OVER 18*/

*age at index date, keep 18 or older;
data over18;
	set diagn_before_ad;
	age = year(indexdate) - yob;
	if age >= 18;
run;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'Aged 18 or older at index', count(distinct patid)
	from over18;
quit;




/*SECTION 10: EXCLUSION CRITERIA*/

*patients with CKD 5, HIV, PCOS or transplant recorded on or before index date;
proc SQL;
	create table excl_patients as
	select distinct a.patid
	from sas.obs_dx_all as a
	inner join over18 as b
	on a.patid = b.patid
	where (a.diagnosis like '%CKD 5%' or a.diagnosis like '%HIV%' 
		   or a.diagnosis like '%PCOS%' or a.diagnosis like '%Transplant%')
		  and a.obsdate <= b.indexdate;
quit;

*remove these patients;
proc SQL;
	create table no_exclusions as
	select *
	from over18
	where patid not in (select patid from excl_patients);
quit;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'No CKD 5, HIV, PCOS or transplant before index', count(distinct patid)
	from no_exclusions;
quit;




/*SECTION 11: ONLY STUDIED ANTIDIABETICS IN THE FIRST 30 DAYS*/

*patients with a non-studied antidiabetic (e.g. insulin) from index to index + 30 days;
proc SQL;
	create table not_studied_patients as
	select distinct a.patid
	from sas.rx_t2d as a
	inner join no_exclusions as b
	on a.patid = b.patid
	where a.prodcodeid in (select prodcodeid from codes.ad_codes)
		  and a.prodcodeid not in (select prodcodeid from codes.studied_ad)
		  and a.issuedate between b.indexdate and b.indexdate + 30;
quit;

*final cohort;
proc SQL;
	create table sas.final_cohort as
	select patid, indexdate, diagn_date, gender, yob, age
	from no_exclusions
	where patid not in (select patid from not_studied_patients);
quit;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'No non-studied antidiabetic (e.g. insulin) from index to index + 30 days', count(distinct patid)
	from sas.final_cohort;
quit;

*check the flowchart;
proc print data=sas.flowchart noobs; run;

* clean up!;
proc delete data=initiators; run;
proc delete data=enough_data; run;
proc delete data=diagn_before_ad; run;
proc delete data=over18; run;
proc delete data=excl_patients; run;
proc delete data=no_exclusions; run;
proc delete data=not_studied_patients; run;





/*SECTION 12: CONCOMITANT MEDICATION*/

*cardiovascular prescriptions from 365 days before index up to index, 1 = at least one prescription;
proc SQL;
	create table concomitant as
	select a.patid,
		   max(case when b.drug_class = 'TD'  then 1 else 0 end) as thiazide_diur,
		   max(case when b.drug_class = 'LD'  then 1 else 0 end) as loop_diur,
		   max(case when b.drug_class = 'BB'  then 1 else 0 end) as beta_block,
		   max(case when b.drug_class = 'Ca'  then 1 else 0 end) as Ca_block,
		   max(case when b.drug_class = 'RAS' then 1 else 0 end) as RAS_modul,
		   max(case when b.drug_class = 'LLD' then 1 else 0 end) as lipid_low
	from sas.rx_t2d as a
	inner join codes.prodcodes as b
	on a.prodcodeid = b.prodcodeid
	inner join sas.final_cohort as c
	on a.patid = c.patid
	where b.disease_condition like 'Cardiovascular system'
		  and a.issuedate between c.indexdate - 365 and c.indexdate
	group by a.patid;
quit;




/*SECTION 13: COMORBIDITIES*/

*whole history before index (dx_lookback in section 0), except obesity and smoking: only the 365 days before index;
*ckd_code = 1 if any CKD code (CKD 1-4 or CKD 5) before index;
proc SQL;
	create table comorb as
	select a.patid,
		   max(case when a.diagnosis = 'Obesity'        and a.obsdate >= b.indexdate - 365 then 1 else 0 end) as obesity,
		   max(case when a.diagnosis = 'Smoking'        and a.obsdate >= b.indexdate - 365 then 1 else 0 end) as smoking,
		   max(case when a.diagnosis = 'Hypertension'   then 1 else 0 end) as hypertension,
		   max(case when a.diagnosis = 'Hyperlipidemia' then 1 else 0 end) as hyperlipidemia,
		   max(case when a.diagnosis in ('MI','Heart failure','Stroke','TIA','IHD','PAD','Angina') 
		            then 1 else 0 end) as CVD,
		   max(case when a.diagnosis in ('CKD 1-4', 'CKD 5') then 1 else 0 end) as ckd_code,
		   max(case when a.diagnosis = 'Nephropathy'    then 1 else 0 end) as nephropathy,
		   max(case when a.diagnosis = 'Neuropathy'     then 1 else 0 end) as neuropathy,
		   max(case when a.diagnosis = 'Retinopathy'    then 1 else 0 end) as retinopathy
	from sas.obs_dx_all as a
	inner join sas.final_cohort as b
	on a.patid = b.patid
	where a.obsdate <= b.indexdate
		  and a.obsdate >= b.indexdate - &dx_lookback
	group by a.patid;
quit;

*check the percentage of patients with each comorbidity;
proc means data=comorb mean;
	var obesity smoking hypertension hyperlipidemia CVD ckd_code nephropathy neuropathy retinopathy;
run;



/*SECTION 14: OBSERVATIONS 365 DAYS BEFORE INDEX*/

*macro: reads the 10 observation files one at a time, keeps records of the final cohort from 365 days before index up to index;
*the loop stops with an error message if a file was not processed;
%macro extract_cohort_obs;
	%do i = 1 %to 10;
		proc SQL;
			create table piece as
			select patid, medcodeid, obsdate, value, numunitid
			from raw.observation_t2dm_monika&i
			where patid in (select patid from sas.final_cohort)
				  and obsdate between &study_start - 365 and &study_end;

			create table piece2 as
			select a.*, b.indexdate
			from piece as a
			inner join sas.final_cohort as b
			on a.patid = b.patid
			where a.obsdate between b.indexdate - 365 and b.indexdate;
		quit;

		%if not %sysfunc(exist(piece2)) %then %do;
			%put ERROR: observation file &i was not processed - the loop is stopped.;
			%return;
		%end;

		proc append base=sas.cohort_obs data=piece2; run;
		proc delete data=piece; run;
		proc delete data=piece2; run;
	%end;
%mend;

*delete leftovers from an earlier run (a WARNING that the file does not exist is fine);
proc delete data=sas.cohort_obs; run;

*run the macro (about 1 hour);
%extract_cohort_obs;

*OFFICE VISITS: number of different days with any record in the year before index;
proc SQL;
	create table officevisits as
	select patid, count(distinct obsdate) as officevisits
	from sas.cohort_obs
	group by patid;
quit;

*EGFR: all values;
proc SQL;
	create table egfr_all as
	select a.patid, a.obsdate, a.value as eGFR
	from sas.cohort_obs as a
	inner join codes.egfr_codes as b
	on a.medcodeid = b.medcodeid
	where a.value is not null;
quit;

*remove implausible values;
data egfr_clean;
	set egfr_all;
	if 1 <= eGFR <= 200;
run;

proc sort data=egfr_clean;
	by patid obsdate;
run;

*last valid eGFR before index;
data egfr_last;
	set egfr_clean;
	by patid;
	if last.patid;
	keep patid eGFR;
run;

*HBA1C: all values;
proc SQL;
	create table hba1c_all as
	select a.patid, a.obsdate, a.value
	from sas.cohort_obs as a
	inner join codes.hba1c_codes as b
	on a.medcodeid = b.medcodeid
	where a.value is not null;
quit;

*values up to 20 are %, values above 20 are mmol/mol and converted to %, then implausible values removed;
data hba1c_clean;
	set hba1c_all;
	if value <= 20 then HbA1c = value;
	else HbA1c = value * 0.09148 + 2.152;
	HbA1c = round(HbA1c, 0.1);
	if 0 < HbA1c <= 20.7;
run;

proc sort data=hba1c_clean;
	by patid obsdate;
run;

*last valid HbA1c before index;
data hba1c_last;
	set hba1c_clean;
	by patid;
	if last.patid;
	keep patid HbA1c;
run;

*UACR: all records, values in mg/mmol;
proc SQL;
	create table uacr_all as
	select a.patid, a.obsdate, a.value as UACR
	from sas.cohort_obs as a
	inner join codes.uacr_codes as b
	on a.medcodeid = b.medcodeid
	where a.value is not null and a.value >= 0;
quit;

proc sort data=uacr_all;
	by patid obsdate;
run;

*last UACR before index, albuminuria = UACR 3 mg/mmol or higher, KDIGO category A1 A2 A3;
data uacr_last;
	set uacr_all;
	by patid;
	if last.patid;
	if UACR >= 3 then albuminuria = 1;
	else albuminuria = 0;
	if UACR < 3 then uacr_cat = 1;
	else if UACR <= 30 then uacr_cat = 2;
	else uacr_cat = 3;
	keep patid UACR albuminuria uacr_cat;
run;

*ALBUMINURIA CODES in the year before index;
proc SQL;
	create table albuminuria_code as
	select distinct a.patid, 1 as alb_code
	from sas.cohort_obs as a
	inner join codes.albuminuria as b
	on a.medcodeid = b.medcodeid;
quit;

*BMI: BMI, weight and height records by medcodeid, or by numunitid when medcodeid is missing;
proc SQL;
	create table bmi_records as
	select a.patid, a.obsdate, a.value, a.numunitid, b.measurement_type
	from sas.cohort_obs as a
	inner join codes.BMIWeightHeight_medcodes as b
	on a.medcodeid = b.medcodeid
	where a.value is not null and a.value ne 0

	union all

	select a.patid, a.obsdate, a.value, a.numunitid, c.measurement_type
	from sas.cohort_obs as a
	inner join codes.BMIWeightHeight_numunitcodes as c
	on a.numunitid = c.numunitid
	where a.medcodeid = '' and a.value is not null and a.value ne 0;
quit;

*one column per measurement, height in cm converted to m;
data bmi_cols;
	set bmi_records;
	if measurement_type = 'Body Mass Index' then BMI = value;
	else if measurement_type = 'Weight' then WeightKG = round(value, 0.1);
	else if measurement_type = 'Height' then do;
		if numunitid in (122, 408, 1863) then HeightM = value / 100;
		else HeightM = value;
		HeightM = round(HeightM, 0.01);
	end;
run;

proc SQL;
	*entered BMI within range, one value per day;
	create table bmi_entered as
	select patid, obsdate, mean(BMI) as BMI_entered
	from bmi_cols
	where 7 <= BMI <= 260
	group by patid, obsdate;

	*weight within range, days with more than one different weight dropped;
	create table weight_day as
	select patid, obsdate, max(WeightKG) as Weight
	from bmi_cols
	where 2 <= WeightKG <= 450
	group by patid, obsdate
	having count(distinct WeightKG) = 1;

	*height within range, one average height per patient;
	create table height_pt as
	select patid, mean(HeightM) as Height
	from bmi_cols
	where 0.5 <= HeightM <= 2.8
	group by patid;

	*calculated BMI for every day with a weight;
	create table bmi_calc as
	select a.patid, a.obsdate, 
		   round(a.Weight / (b.Height * b.Height), 0.01) as BMI_calc
	from weight_day as a
	inner join height_pt as b
	on a.patid = b.patid;
quit;

*entered and calculated BMI of the same day on one row;
data bmi_both;
	set bmi_entered bmi_calc;
run;

proc SQL;
	create table bmi_day as
	select patid, obsdate, max(BMI_entered) as BMI_entered, max(BMI_calc) as BMI_calc
	from bmi_both
	group by patid, obsdate;
quit;

*use entered BMI, if missing use calculated BMI;
data bmi_final;
	set bmi_day;
	if BMI_entered ne . then BMI = BMI_entered;
	else BMI = BMI_calc;
	if 7 <= BMI <= 260;
run;

proc sort data=bmi_final;
	by patid obsdate;
run;

*last BMI before index;
data bmi_last;
	set bmi_final;
	by patid;
	if last.patid;
	keep patid BMI;
run;

*number of patients with each measurement in the log;
proc SQL noprint;
	select count(*) into :n_egfr from egfr_last;
	select count(*) into :n_hba1c from hba1c_last;
	select count(*) into :n_uacr from uacr_last;
	select count(*) into :n_albcode from albuminuria_code;
	select count(*) into :n_bmi from bmi_last;
quit;
%put CHECK: egfr=&n_egfr hba1c=&n_hba1c uacr=&n_uacr albuminuria_code=&n_albcode bmi=&n_bmi;

* clean up!;
proc delete data=egfr_all; run;
proc delete data=egfr_clean; run;
proc delete data=hba1c_all; run;
proc delete data=hba1c_clean; run;
proc delete data=uacr_all; run;
proc delete data=bmi_records; run;
proc delete data=bmi_cols; run;
proc delete data=bmi_entered; run;
proc delete data=weight_day; run;
proc delete data=height_pt; run;
proc delete data=bmi_calc; run;
proc delete data=bmi_both; run;
proc delete data=bmi_day; run;
proc delete data=bmi_final; run;




/*SECTION 15: FIRST-LINE TREATMENT GROUPS*/

*studied antidiabetics prescribed from index to index + 30 days (main analysis);
proc SQL;
	create table prescriptions_after as
	select a.patid, a.issuedate, b.drug_class
	from sas.rx_t2d as a
	inner join codes.studied_ad as b
	on a.prodcodeid = b.prodcodeid
	inner join sas.final_cohort as c
	on a.patid = c.patid
	where a.issuedate between c.indexdate and c.indexdate + 30;
quit;

*split combination drugs into one row per drug class;
data split_drug_classes;
	set prescriptions_after;
	length class $50;
	n_parts = countw(drug_class, '+');
	do i = 1 to n_parts;
		class = strip(scan(drug_class, i, '+'));
		output;
	end;
	keep patid class;
run;

*each class once per patient, in alphabetical order;
proc sort data=split_drug_classes nodupkey;
	by patid class;
run;

*check if everything is split;
proc freq data=split_drug_classes;
	tables class;
run;

*concatenate the classes per patient;
data concatenated_classes;
	set split_drug_classes;
	by patid;
	length firstline $200;
	retain firstline;
	if first.patid then firstline = class;
	else firstline = catx(', ', firstline, class);
	if last.patid then output;
	keep patid firstline;
run;

*number of classes and treatment group;
data groups;
	set concatenated_classes;
	length group $50;
	classes = countw(firstline, ',');
	if classes = 1 then group = firstline;
	else if find(firstline, 'SGLT-2i') > 0 or find(firstline, 'GLP-1a') > 0 then
		group = 'Combo with SGLT-2i|GLP-1a';
	else group = 'Other Combo';
run;

*check the groups;
proc freq data=groups;
	tables firstline group;
run;

* clean up!;
proc delete data=prescriptions_after; run;
proc delete data=split_drug_classes; run;
proc delete data=concatenated_classes; run;




/*SAVE COVARIATE TABLES*/

*save the covariate tables permanently so they survive closing SAS;
proc copy in=work out=sas;
	select concomitant comorb officevisits egfr_last hba1c_last uacr_last albuminuria_code bmi_last groups;
run;




/*SECTION 16: FINAL DATASET*/

*combine everything, one row per patient;
proc SQL;
	create table all_chars as
	select a.patid, a.indexdate, a.diagn_date, a.gender, a.age,
		   h.firstline, h.classes, h.group,
		   b.officevisits, c.BMI, d.HbA1c, k.eGFR, f.UACR, f.uacr_cat,
		   f.albuminuria as alb_uacr, m.alb_code,
		   e.obesity, e.smoking, e.hypertension, e.hyperlipidemia,
		   e.CVD, e.ckd_code, e.nephropathy, e.neuropathy, e.retinopathy,
		   g.thiazide_diur, g.loop_diur, g.beta_block, g.Ca_block, g.RAS_modul, g.lipid_low
	from sas.final_cohort as a
	left join officevisits     as b on a.patid = b.patid
	left join bmi_last         as c on a.patid = c.patid
	left join hba1c_last       as d on a.patid = d.patid
	left join comorb           as e on a.patid = e.patid
	left join uacr_last        as f on a.patid = f.patid
	left join concomitant      as g on a.patid = g.patid
	left join groups           as h on a.patid = h.patid
	left join egfr_last        as k on a.patid = k.patid
	left join albuminuria_code as m on a.patid = m.patid;
quit;

data sas.dataset_t2d;
	set all_chars;

	*sex: male = 1, female = 0, other = missing;
	if gender = 1 then male_sex = 1;
	else if gender = 2 then male_sex = 0;
	else male_sex = .;

	*days from diagnosis to first prescription;
	daysfromdiagn = indexdate - diagn_date;

	*no record = 0, BMI HbA1c eGFR UACR and uacr_cat stay missing;
	if missing(officevisits)   then officevisits = 0;
	if missing(obesity)        then obesity = 0;
	if missing(smoking)        then smoking = 0;
	if missing(hypertension)   then hypertension = 0;
	if missing(hyperlipidemia) then hyperlipidemia = 0;
	if missing(alb_uacr)       then alb_uacr = 0;
	if missing(alb_code)       then alb_code = 0;
	if missing(CVD)            then CVD = 0;
	if missing(ckd_code)       then ckd_code = 0;
	if missing(nephropathy)    then nephropathy = 0;
	if missing(neuropathy)     then neuropathy = 0;
	if missing(retinopathy)    then retinopathy = 0;
	if missing(thiazide_diur)  then thiazide_diur = 0;
	if missing(loop_diur)      then loop_diur = 0;
	if missing(beta_block)     then beta_block = 0;
	if missing(Ca_block)       then Ca_block = 0;
	if missing(RAS_modul)      then RAS_modul = 0;
	if missing(lipid_low)      then lipid_low = 0;

	*albuminuria = UACR 3 mg/mmol or higher, or an albuminuria code in the year before index;
	albuminuria = max(alb_uacr, alb_code);

	*CKD stage from the last eGFR, eGFR 90+ with a CKD code = stage 1, no eGFR = unknown;
	if eGFR = . then ckd_stage = .;
	else if eGFR >= 90 and ckd_code = 1 then ckd_stage = 1;
	else if eGFR >= 90 then ckd_stage = 0;
	else if eGFR >= 60 then ckd_stage = 2;
	else if eGFR >= 30 then ckd_stage = 3;
	else if eGFR >= 15 then ckd_stage = 4;
	else ckd_stage = 5;

	*one yes/no variable per CKD stage;
	ckd0 = (ckd_stage = 0);
	ckd1 = (ckd_stage = 1);
	ckd2 = (ckd_stage = 2);
	ckd3 = (ckd_stage = 3);
	ckd4 = (ckd_stage = 4);
	ckd5 = (ckd_stage = 5);
	ckd_unknown = (ckd_stage = .);

	*obesity = obesity code in the last year or last BMI 30 or higher;
	if BMI >= 30 then obesity = 1;

	*CV risk: age 55 or older and 2 or more risk factors;
	riskfactors = sum(obesity, smoking, hypertension, hyperlipidemia, albuminuria);
	if age >= 55 and riskfactors >= 2 then CV_risk = 1;
	else CV_risk = 0;

	drop gender riskfactors;
	format indexdate diagn_date DDMMYY10.;
run;

*check continuous variables;
proc means data=sas.dataset_t2d n nmiss mean min max;
	var age daysfromdiagn officevisits BMI HbA1c eGFR UACR;
run;

*check categorical variables;
proc freq data=sas.dataset_t2d;
	tables ckd_stage uacr_cat / missing;
	tables alb_uacr*alb_code / norow nocol nopercent;
	tables group male_sex CV_risk albuminuria CVD ckd_code nephropathy neuropathy retinopathy
		   thiazide_diur loop_diur beta_block Ca_block RAS_modul lipid_low;
run;





/*SECTION 17: EXTRA VARIABLES FOR THE REVIEWERS*/

*heart failure recorded on or before index;
proc SQL;
	create table hf as
	select distinct a.patid, 1 as heart_failure
	from sas.obs_dx_all as a
	inner join sas.final_cohort as b
	on a.patid = b.patid
	where a.diagnosis = 'Heart failure' and a.obsdate <= b.indexdate;
quit;

*studied antidiabetic prescriptions from index to index + 90 days with the day after index;
proc SQL;
	create table rx_first90 as
	select a.patid, a.issuedate - c.indexdate as day, b.drug_class
	from sas.rx_t2d as a
	inner join codes.studied_ad as b
	on a.prodcodeid = b.prodcodeid
	inner join sas.final_cohort as c
	on a.patid = c.patid
	where a.issuedate between c.indexdate and c.indexdate + 90;
quit;

*split combination drugs into one row per drug class;
data rx_first90_split;
	set rx_first90;
	length class $50;
	n_parts = countw(drug_class, '+');
	do i = 1 to n_parts;
		class = strip(scan(drug_class, i, '+'));
		output;
	end;
	keep patid day class;
run;

*macro: treatment group using only prescriptions from index to index + the given number of days;
%macro make_groups(days);
	proc sort data=rx_first90_split (where=(day <= &days)) out=split_&days nodupkey;
		by patid class;
	run;

	data groups_&days;
		set split_&days;
		by patid;
		length firstline_&days $200 group_&days $50;
		retain firstline_&days;
		if first.patid then firstline_&days = class;
		else firstline_&days = catx(', ', firstline_&days, class);
		if last.patid then do;
			classes_&days = countw(firstline_&days, ',');
			if classes_&days = 1 then group_&days = firstline_&days;
			else if find(firstline_&days, 'SGLT-2i') > 0 or find(firstline_&days, 'GLP-1a') > 0 then
				group_&days = 'Combo with SGLT-2i|GLP-1a';
			else group_&days = 'Other Combo';
			output;
		end;
		keep patid firstline_&days classes_&days group_&days;
	run;
%mend;

*groups with a same-day, 30-day and 90-day window;
%make_groups(0);
%make_groups(30);
%make_groups(90);

*check: the 30-day group from this macro should be the same as group from section 15 (should be 0);
proc SQL;
	select count(*) as different_groups
	from sas.dataset_t2d as a
	inner join groups_30 as b
	on a.patid = b.patid
	where a.group ne b.group_30;
quit;

*add everything to the final dataset, lookback = days registered before index;
proc SQL;
	create table dataset_extra as
	select a.*, b.heart_failure,
		   c.group_0, c.firstline_0, c.classes_0,
		   d.group_90, d.firstline_90, d.classes_90,
		   a.indexdate - f.regstartdate as lookback_days
	from sas.dataset_t2d as a
	left join hf as b on a.patid = b.patid
	left join groups_0 as c on a.patid = c.patid
	left join groups_90 as d on a.patid = d.patid
	left join sas.t2d_only as f on a.patid = f.patid;
quit;

*final dataset without thiazolidinedione, meglitinide and unclassified monotherapy (too few patients);
data sas.dataset_t2d_final;
	set dataset_extra;
	if missing(heart_failure) then heart_failure = 0;
	if group in ('TZD', 'MEG', 'Other') then delete;
run;

*flowchart;
proc SQL;
	insert into sas.flowchart
	select 'No thiazolidinedione, meglitinide or unclassified monotherapy (FINAL COHORT)', count(distinct patid)
	from sas.dataset_t2d_final;
quit;

proc print data=sas.flowchart noobs; run;

*check the new variables;
proc freq data=sas.dataset_t2d_final;
	tables heart_failure group_0 group group_90 CV_risk;
run;

*export for R;
proc export data=sas.dataset_t2d_final
	outfile="&project\4_Output\dataset_t2d_final_30d.txt"
	dbms=dlm
	replace;
	delimiter='09'x;
run;

*export the flowchart;
proc export data=sas.flowchart
	outfile="&project\4_Output\flowchart_30d.txt"
	dbms=dlm
	replace;
	delimiter='09'x;
run;

* clean up!;
proc delete data=hf; run;
proc delete data=rx_first90; run;
proc delete data=rx_first90_split; run;
proc delete data=split_0; run;
proc delete data=split_30; run;
proc delete data=split_90; run;
proc delete data=groups_0; run;
proc delete data=groups_30; run;
proc delete data=groups_90; run;
proc delete data=dataset_extra; run;
