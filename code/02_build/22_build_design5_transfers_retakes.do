/**********************************************************************
* 22_build_design5_transfers_retakes.do
*
* Design V outcomes for the 2026-11-24 meeting (issue #10): does a
* larger entering cohort make inframarginal students switch programs or
* retake the PSU? (hypothesis behind the positive effect on graduation
* from any university). One row per Design V student (as 50/54).
*
*   Enrollment status in t+1 and t+2 (MINEDUC enrollment, undergraduate,
*   one row per student-program), relative to the program the student
*   enrolled in in t (the origin):
*     origin   : the student's enrollment record in t whose DEMRE code
*                (harmonized, XXYY -> XX0YY) is the Design V program
*                (origin_type 1); when no record carries it (DEMRE codes
*                are sparse before 2013), the record at the program's
*                university (DEMRE university -> modal cod_inst) whose
*                program started in t (origin_type 2). Gives the origin
*                MINEDUC program (codigo_unico) and institution
*                (cod_inst). Outcomes are missing when the origin is not
*                found (mostly students who did not enroll in the
*                Design V program).
*     status_k (k = 1, 2), by precedence:
*                1 stay: enrolled in the origin program (same codigo_unico
*                  or same DEMRE code)
*                2 internal switch: enrolled in another program of the
*                  same institution, not in the origin program
*                3 external switch: enrolled only in another institution
*                4 not enrolled in any undergraduate program
*     switch_1  : status_1 in {2, 3}; switch_int_1, switch_ext_1, out_1
*     switch_2y : switched (status 2 or 3) in t+1 or t+2 (the "transfer
*                 within the first 2 years" of the meeting)
*     out_2y    : not enrolled in t+1 nor in t+2
*     switch_new_2 (int, ext): first switch in t+2 (no switch in t+1),
*                 so that switch_2y = switch_1 + switch_new_2
*     out_2     : not enrolled in t+2
*
*   PSU retake (PSU registration files, A_INSCRITOS_PUNTAJES):
*     retake_1  : took the PSU in t+1 with a valid score: language-math
*                 average > 0 and at least one elective test (history or
*                 science) > 0, the requirement to apply (98% of those
*                 with language-math also have an elective)
*     retake_2  : took the PSU in t+2
*     retake_2y : took the PSU in t+1 or t+2 (as 02_build/10 for the RDD)
*     reg_1, reg_2: registered for the PSU in t+1 / t+2
*     reg_2y    : registered for the PSU in t+1 or t+2
*
*   All outcomes are 0/1 (the analysis scales them to pp).
*
* Inputs:  $processed/design5_individual_2007_2016.dta (02_build/16)
*          $processed/check_06b_titulados_all.dta (last cohort)
*          $mat_raw/Matrícula_Ed_Superior_YYYY.csv (2007-2018)
*          $psu_raw/A_INSCRITOS_PUNTAJES_PSU_YYYY_PRIV_MRUN.csv (2008-2018)
* Output:  $processed/design5_transfers_retakes_2007_2016.dta
**********************************************************************/

clear all
set more off
do "code/config.do"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

capture program drop harmonize_code
program define harmonize_code
    args in out
    tempvar s
    gen `s' = strtrim(string(`in', "%12.0f"))
    gen long `out' = `in'
    replace `out' = real(substr(`s', 1, length(`s')-2) + "0" + ///
        substr(`s', length(`s')-1, 2)) if length(`s') == 4
end

/**********************************************************************
* 1. Design V students (as 50/54)
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
keep mrun ao_proceso codigo_carrera_harmonized enrolls_target
isid mrun
tempfile keys
save `keys'
keep mrun
tempfile ids
save `ids'

/**********************************************************************
* 2. PSU: took / registered by student-year, 2008-2018
**********************************************************************/

tempfile psu
forvalues y = 2008/2018 {
    di as result "PSU `y'"
    import delimited "$psu_raw/A_INSCRITOS_PUNTAJES_PSU_`y'_PRIV_MRUN.csv", ///
        delimiter(";") varnames(1) clear encoding(windows-1252) stringcols(_all)
    rename *, lower
    foreach v of varlist * {
        if strpos("`v'", "mrun") & "`v'" != "mrun" rename `v' mrun
    }
    foreach v in hycs_actual ciencias_actual {
        capture confirm variable `v'
        if _rc gen `v' = ""
    }
    keep mrun promlm_actual hycs_actual ciencias_actual
    destring mrun promlm_actual hycs_actual ciencias_actual, replace force dpcomma
    drop if missing(mrun)
    * valid score: language-math and at least one elective (history or science)
    gen byte took = promlm_actual > 0 & !missing(promlm_actual) & ///
        ((hycs_actual > 0 & !missing(hycs_actual)) | (ciencias_actual > 0 & !missing(ciencias_actual)))
    gen int psu_year = `y'
    collapse (max) took, by(mrun psu_year)
    merge m:1 mrun using `ids', keep(match) nogen
    if `y' > 2008 append using `psu'
    save `psu', replace
}

/**********************************************************************
* 3. Undergraduate enrollment of the sample students, 2007-2018
**********************************************************************/

tempfile enr
forvalues y = 2007/2018 {
    di as result "Matricula `y'"
    import delimited "$mat_raw/Matrícula_Ed_Superior_`y'.csv", ///
        delimiter(";") varnames(1) clear encoding(utf-8) stringcols(_all)
    rename *, lower
    keep mrun codigo_unico cod_inst codigo_demre nivel_global anio_ing_carr_ori
    replace nivel_global = ustrlower(nivel_global)
    keep if strpos(nivel_global, "pregrado") > 0
    drop nivel_global
    destring mrun cod_inst codigo_demre anio_ing_carr_ori, replace force
    drop if missing(mrun)
    merge m:1 mrun using `ids', keep(match) nogen
    harmonize_code codigo_demre demre_h
    drop codigo_demre
    gen int year = `y'
    if `y' > 2007 append using `enr'
    save `enr', replace
}

/**********************************************************************
* 4. Origin program in t
**********************************************************************/

* university (first two digits of the DEMRE code) -> modal MINEDUC
* institution, from enrollment records that carry the DEMRE code
use `enr', clear
keep if demre_h > 0 & !missing(demre_h, cod_inst)
gen int univ = floor(demre_h / 1000)
contract univ cod_inst
bysort univ (_freq): keep if _n == _N
keep univ cod_inst
rename cod_inst univ_inst
tempfile umap
save `umap'

use `keys', clear
gen int univ = floor(codigo_carrera_harmonized / 1000)
merge m:1 univ using `umap', keep(master match) nogen
rename ao_proceso year
merge 1:m mrun year using `enr', keep(master match)
gen byte in_mat_t = _merge == 3
drop _merge
* origin: (1) record with the program's DEMRE code; (2) fallback when no
* record carries it: record at the program's university whose program
* started in t
gen byte is_demre = demre_h == codigo_carrera_harmonized & in_mat_t
bysort mrun: egen byte has_demre = max(is_demre)
gen byte is_fb = in_mat_t & !has_demre & enrolls_target == 1 & ///
    cod_inst == univ_inst & anio_ing_carr_ori == year
gen byte rank_o = 2 * is_demre + is_fb
bysort mrun (rank_o): gen byte keep_o = _n == _N
keep if keep_o
gen byte origin_type = cond(is_demre, 1, cond(is_fb, 2, 0))
gen str40 origin_cu = codigo_unico if origin_type > 0
gen long origin_inst = cod_inst if origin_type > 0
gen byte origin_found = origin_type > 0
keep mrun year codigo_carrera_harmonized enrolls_target in_mat_t origin_found origin_type origin_cu origin_inst
rename year ao_proceso
bysort mrun: egen byte any_mat_t = max(in_mat_t)
drop in_mat_t
isid mrun
tab origin_found
tab origin_type
tab ao_proceso origin_type, row nofreq
tab enrolls_target origin_type
tempfile orig
save `orig'

/**********************************************************************
* 5. Status in t+1 and t+2
**********************************************************************/

forvalues k = 1/2 {
    use `orig', clear
    gen int year = ao_proceso + `k'
    merge 1:m mrun year using `enr', keep(master match)
    gen byte any = _merge == 3
    drop _merge
    gen byte same_prog = any & origin_found & ///
        (codigo_unico == origin_cu | demre_h == codigo_carrera_harmonized)
    gen byte same_inst = any & origin_found & cod_inst == origin_inst & !same_prog
    gen byte other     = any & origin_found & cod_inst != origin_inst
    collapse (max) any same_prog same_inst other, by(mrun)
    gen byte status_`k' = cond(same_prog, 1, cond(same_inst, 2, cond(other, 3, 4)))
    keep mrun status_`k'
    tempfile st`k'
    save `st`k''
}

/**********************************************************************
* 6. Outcomes
**********************************************************************/

use `orig', clear
merge 1:1 mrun using `st1', nogen
merge 1:1 mrun using `st2', nogen
foreach k in 1 2 {
    replace status_`k' = . if !origin_found
}
label define st 1 "stay" 2 "internal switch" 3 "external switch" 4 "not enrolled"
label values status_1 status_2 st

gen byte switch_1     = inlist(status_1, 2, 3) if !missing(status_1)
gen byte switch_int_1 = status_1 == 2 if !missing(status_1)
gen byte switch_ext_1 = status_1 == 3 if !missing(status_1)
gen byte out_1        = status_1 == 4 if !missing(status_1)
gen byte switch_2y    = inlist(status_1, 2, 3) | inlist(status_2, 2, 3) if !missing(status_1, status_2)
gen byte out_2y       = status_1 == 4 & status_2 == 4 if !missing(status_1, status_2)
* t+2 on its own: first switch in t+2 (no switch in t+1), so that
* switch_2y = switch_1 + switch_new_2
gen byte switch_new_2     = !inlist(status_1, 2, 3) & inlist(status_2, 2, 3) if !missing(status_1, status_2)
gen byte switch_int_new_2 = !inlist(status_1, 2, 3) & status_2 == 2 if !missing(status_1, status_2)
gen byte switch_ext_new_2 = !inlist(status_1, 2, 3) & status_2 == 3 if !missing(status_1, status_2)
gen byte out_2            = status_2 == 4 if !missing(status_2)

* PSU retakes
foreach k in 1 2 {
    preserve
        use `psu', clear
        rename psu_year year_`k'
        rename took took_`k'
        tempfile p`k'
        save `p`k''
    restore
    gen int year_`k' = ao_proceso + `k'
    merge m:1 mrun year_`k' using `p`k'', keep(master match)
    gen byte reg_`k' = _merge == 3
    replace took_`k' = 0 if missing(took_`k')
    drop _merge year_`k'
}
gen byte retake_1  = took_1
gen byte retake_2  = took_2
gen byte retake_2y = took_1 | took_2
gen byte reg_2y    = reg_1 | reg_2
drop took_1 took_2

label variable origin_found "Origin program found in MINEDUC enrollment in t"
label variable origin_type  "Origin found by: 1 DEMRE code, 2 university + entry year t"
label variable switch_1     "Switched program in t+1 (internal or external)"
label variable switch_int_1 "Internal switch in t+1 (same institution)"
label variable switch_ext_1 "External switch in t+1 (other institution)"
label variable out_1        "Not enrolled in t+1"
label variable switch_2y    "Switched program in t+1 or t+2"
label variable out_2y       "Not enrolled in t+1 nor t+2"
label variable retake_1     "Took the PSU in t+1"
label variable retake_2y    "Took the PSU in t+1 or t+2"
label variable reg_2y       "Registered for the PSU in t+1 or t+2"
label variable switch_new_2     "First switch in t+2 (no switch in t+1)"
label variable switch_int_new_2 "First switch in t+2, same institution"
label variable switch_ext_new_2 "First switch in t+2, other institution"
label variable out_2        "Not enrolled in t+2"
label variable retake_2     "Took the PSU in t+2"
label variable reg_1        "Registered for the PSU in t+1"
label variable reg_2        "Registered for the PSU in t+2"

keep mrun ao_proceso origin_found origin_type status_1 status_2 switch_1 switch_int_1 ///
    switch_ext_1 out_1 switch_2y out_2y retake_1 retake_2y reg_2y ///
    switch_new_2 switch_int_new_2 switch_ext_new_2 out_2 retake_2 reg_1 reg_2
compress
isid mrun
tab status_1
tab status_2
summarize switch_1 switch_int_1 switch_ext_1 out_1 switch_2y out_2y retake_1 retake_2y reg_2y
tabstat switch_1 switch_2y out_1 retake_2y, by(ao_proceso) stat(mean)
save "$processed/design5_transfers_retakes_2007_2016.dta", replace
di as result "22_build_design5_transfers_retakes.do finished."
