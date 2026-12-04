*LIBRARY REFERENCES;
libname raw "F:\Users\Panke001\T2DM_aurum_sept2026\1_Raw_data";
libname sas "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files";

*IMPORT CODELIST FROM EXCEL;
proc import out=sas.medcodes 
            datafile= "F:\Users\Panke001\T2DM_aurum_sept2026\2_Data_files\CPRD_Aurum_codelist_Monika.xlsx" 
            dbms=excel replace;
     range="CPRD_Aurum_codes$"; 
     getnames=yes;
     mixed=no;
     scantext=yes;
     usedate=yes;
     scantime=yes;
run;

*EXPORT ONLY THE MEDCODES FOR DIABETES TYPE 2;
data sas.T2DM;
	set sas.medcodes;
	where Diagnosis like 'Diabetes type 2';
	keep medcodeid;
run;

*CHECK THE NUMBER OF OBSERVATIONS IN THE RAW FOR_ASSESSMENT FILE;
proc contents data=raw.for_assessment; run;
*46239831;

*CHECK DISTINCT OBSERVATION TERMS TO VALIDATE;
proc SQL;
	create table terms as
	select distinct medcodeid, term
	from raw.for_assessment
quit;

*SELECT ONLY THE T2DM DIAGNOSES FROM THE RAW FOR_ASSESMENT FILE;
*LEAVE DATE VARIABLES NEEDED FOR STUDY PERIOD PROCESSING;
proc SQL;
	create table for_assessment_1 as
	select a.patid, a.medcodeid, a.obsdate, a.term, a.yob, a.cprd_ddate, a.lcd, a.init, a.exit
	from raw.for_assessment as a
	inner join sas.T2DM as b
	on a.medcodeid = b.medcodeid;
quit;

*REMOVE ROWS WITH MISSING OBSERVATION DATES; 
*SAS UNDERSTANDS MISSING VALUES AS SMALLEST POSSIBLE VALUES (NOT IDEAL FOR SELECTING FIRST OBSERVATION DATE);
proc sql;
	create table for_assessment_2 as
	select *
	from for_assessment_1
	where obsdate is not null;
quit;

**Clean Up!;
proc delete data=for_assessment_1; run;

*SORT BY PATIENT ID AND OBSERVATION DATE;
proc sort data = for_assessment_2;
	by patid obsdate;
run;

*REMOVE PATIENTS WHO ARE NOT ALIVE/ON RECORD FOR THE STUDY PERIOD (2012-2025);
proc SQL;
	create table on_record as
	select *
	from for_assessment_2
	where exit > '31DEC2011'd;
quit;

**Clean Up!;
proc delete data=for_assessment_2; run;

*SELECT ONLY THE FIRST DIAGNOSIS FOR DISTINCT PATIENTS;
data first_date;
	set on_record;
	by patid;
	if first.patid;
run;

**Clean Up!;
proc delete data=on_record; run;

*SELECT ONLY THE PATIENT ID'S;
*THEY WILL BE USED TO EXTRACT DATA OF THESE PATIENTS;
proc SQL;
	create table sas.patients as
	select patid
	from first_date;
quit;


