/**********************************************************************
* 57_design5_tm1_mechanisms.do
*
* Design V (issue #10): what drives the positive coefficient on seats
* in t-1 in the distributed lag (52)? Seats of the year before entry do
* not move entrants in t, PSU or predicted graduation (52b), and the
* coefficient survives university x year and field x year FE (55) and
* university finances (49). Five checks, main ROL (1st preference + set
* of universities), specifications (b) and (c) of the results slide:
*
*   T1 timing: Z_t of 02_build/13 (Z_total_cupos) vs. the Oferta
*      Academica series used for the lags (same year and t-1): if the
*      two were shifted by a year, "t-1" would be the own year
*   T2 other cohort characteristics as outcome of the distributed lag:
*      program was the student's first preference; number of
*      applications; recent high-school graduate (graduated in t-1);
*      years since high-school graduation; registered for the PSU in an
*      earlier year (repeat applicant). No individual controls.
*   T3 graduation with program-specific linear trends
*   T4 capacity carry-over: graduation, coefficient on seats in t-1
*      separately when seats fall from t-1 to t (down = 1) or not
*   T5 where the t-1 coefficient sits: graduation distributed lag by
*      program size (mean entrants, above/below the median program),
*      selectivity (mean entrant PSU, above/below the median program)
*      and CRUCH vs. other universities
*
*   distributed lag: y_i = sum_{k=-3..3} g_k Z_p,t+k/10 + x_i'd + c_pt'a
*      + phi_p + [phi_t | phi_u(p)t + phi_f(p)t] + phi_ROL(i) + e_i
*      (as 52; x_i only for graduation); cohorts 2010-2016
*   SE: clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_tm1_mechanisms.csv   every coefficient (test, group, spec,
*                              outcome, k)
*   im_d5_tm1_timing.csv       T1 comparison of the two seat series
*
* Inputs: as 52, plus $psu_raw/A_INSCRITOS_PUNTAJES_PSU_YYYY_PRIV_MRUN.csv
*         (2004-2016: year of high-school graduation, earlier PSU
*         registrations)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"
cap mkdir "$im_out/tables"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

/**********************************************************************
* 1. PSU registrations: year of high-school graduation, first year
**********************************************************************/

tempfile reg
forvalues y = 2004/2016 {
    import delimited "$psu_raw/A_INSCRITOS_PUNTAJES_PSU_`y'_PRIV_MRUN.csv", ///
        delimiter(";") varnames(1) clear encoding(windows-1252) stringcols(_all)
    rename *, lower
    capture rename año_egreso egr
    if _rc {
        capture ds *egreso*
        if !_rc rename `: word 1 of `r(varlist)'' egr
        else gen egr = ""
    }
    keep mrun egr
    destring mrun egr, replace force
    drop if missing(mrun)
    gen int py = `y'
    if `y' > 2004 append using `reg'
    save `reg', replace
}
* first registration year of each student
preserve
    collapse (min) first_py = py, by(mrun)
    tempfile firstreg
    save `firstreg'
restore
* year of high-school graduation reported in each registration year
rename py ao_proceso
duplicates drop mrun ao_proceso, force
tempfile egrt
save `egrt'

/**********************************************************************
* 2. Instrument leads and lags (as 52), keeping the same-year series
**********************************************************************/

capture program drop harmonize_code
program define harmonize_code
    args in out
    tempvar s
    gen `s' = strtrim(string(`in', "%12.0f"))
    gen long `out' = `in'
    replace `out' = real(substr(`s', 1, length(`s')-2) + "0" + ///
        substr(`s', length(`s')-1, 2)) if length(`s') == 4
end

tempfile zx
forvalues y = 2007/2019 {
    import excel using "$demre_raw/Postulacion/OfertaAcadémica_Admisión`y'.xlsx", ///
        firstrow clear allstring
    rename *, upper
    capture rename CODIGO_CARRERA CODIGO
    keep CODIGO TOTAL_CUPOS
    destring CODIGO TOTAL_CUPOS, replace force
    drop if missing(CODIGO)
    gen int ao_proceso = `y'
    if `y' > 2007 append using `zx'
    save `zx', replace
}
harmonize_code CODIGO codigo_carrera_harmonized
collapse (max) zx = TOTAL_CUPOS, by(codigo_carrera_harmonized ao_proceso)
replace zx = . if zx <= 0
xtset codigo_carrera_harmonized ao_proceso
gen double X0 = zx / 10
foreach k in 1 2 3 {
    gen double Zm`k' = L`k'.zx / 10
    gen double Zp`k' = F`k'.zx / 10
}
keep codigo_carrera_harmonized ao_proceso X0 Zm? Zp?
tempfile zll
save `zll'

/**********************************************************************
* 3. Sample (as 52), outcomes, controls
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
merge m:1 codigo_carrera_harmonized ao_proceso using `zll', keep(master match) nogen
merge m:1 codigo_carrera_harmonized ao_proceso ///
    using "$processed/program_year_controls_2007_2016.dta", ///
    keep(master match) gen(_m_ctrl)
merge 1:1 mrun ao_proceso using `egrt', keep(master match) nogen
merge m:1 mrun using `firstreg', keep(master match) nogen

egen long pt         = group(program_id_rank_analysis ao_proceso)
egen long programs   = group(program_id_rank_analysis)
egen long uni_year   = group(sigla_universidad ao_proceso)
egen long field_year = group(field ao_proceso)
gen double y_program = 100 * graduates_enrolled_program_8y
gen double Z10 = Z_total_cupos / 10

* T2 outcomes
gen double first_pref = 100 * (preferencia == 1) if !missing(preferencia)
gen double recent     = 100 * (egr == ao_proceso - 1) if !missing(egr)
gen double yrs_hs     = ao_proceso - 1 - egr if inrange(ao_proceso - 1 - egr, 0, 30)
gen double repeat     = 100 * (first_py < ao_proceso) if !missing(first_py)
summarize first_pref n_apps recent yrs_hs repeat

local ctrl ""
foreach v in psu_lm nem female priv mun {
    gen double c_`v' = cond(missing(`v'), 0, `v')
    gen byte   m_`v' = missing(`v')
    local ctrl "`ctrl' c_`v' m_`v'"
}
local b_dem "ld_apps_l1 ld_apps1_l1 ld_wait_l1 d_score1_l1"
local b_acc "m_acred_carr m_acred_inst m_acred_inst_years m_ltuition m_diurno m_duration"
local cpt ""
foreach b in dem acc {
    foreach v of local b_`b' {
        gen byte mi_`v' = missing(`v')
        quietly summarize mi_`v'
        replace `v' = 0 if mi_`v'
        local cpt "`cpt' `v'"
        if r(max) > 0 local cpt "`cpt' mi_`v'"
    }
}
local fe2 "programs ao_proceso rol_top1u"
local fe3 "programs uni_year field_year rol_top1u"
local terms "Zm3 Zm2 Zm1 Z10 Zp1 Zp2 Zp3"
gen byte dl = !missing(Zm3, Zm2, Zm1, Z10, Zp1, Zp2, Zp3)

* T5 groups (program level, over the distributed-lag sample)
bysort programs: egen double size_p = mean(N_total_enter) if dl
bysort programs: egen double sel_p  = mean(psu_lm) if dl
preserve
    keep if dl
    bysort programs: keep if _n == 1
    quietly summarize size_p, detail
    local med_size = r(p50)
    quietly summarize sel_p, detail
    local med_sel = r(p50)
restore
gen byte g_big  = size_p > `med_size' if !missing(size_p)
gen byte g_sel  = sel_p  > `med_sel'  if !missing(sel_p)
gen byte g_cruch = x_cruch == 1 if !missing(x_cruch)
tab g_big if dl
tab g_sel if dl
tab g_cruch if dl

/**********************************************************************
* 4. T1 timing check
**********************************************************************/

preserve
    keep if dl
    bysort pt: keep if _n == 1
    gen byte same0 = abs(Z10 - X0) < 1e-6 if !missing(Z10, X0)
    gen byte same1 = abs(Z10 - Zm1) < 1e-6 if !missing(Z10, Zm1)
    correlate Z10 X0 Zm1
    summarize same0 same1
    gen double d0 = Z10 - X0
    summarize d0, detail
    collapse (mean) same0 same1 (count) n = same0, by(ao_proceso)
    list, noobs
    export delimited using "$im_out/tables/im_d5_tm1_timing.csv", replace
restore

/**********************************************************************
* 5. Estimation
**********************************************************************/

tempname P
tempfile res
postfile `P' str4 test str8 grp byte spec str12 dv int k double(b se p) long N ///
    using `res', replace

capture program drop postdl
program define postdl
    args P test grp spec dv
    local k = -3
    foreach v in Zm3 Zm2 Zm1 Z10 Zp1 Zp2 Zp3 {
        post `P' ("`test'") ("`grp'") (`spec') ("`dv'") (`k') (_b[`v']) (_se[`v']) ///
            (2 * ttail(e(df_r), abs(_b[`v'] / _se[`v']))) (e(N))
        local ++k
    }
    di as result "`test' `grp' s`spec' `dv': t-1 " %7.3f _b[Zm1] " (" %6.3f _se[Zm1] ///
        ")  t " %7.3f _b[Z10] " (" %6.3f _se[Z10] ")  N=" e(N)
end

foreach s in 2 3 {
    * reference: graduation (= 52 main ROL)
    quietly reghdfe y_program `terms' `ctrl' `cpt' if dl, absorb(`fe`s'') vce(cluster pt)
    postdl `P' REF all `s' y_program

    * T2: other cohort characteristics (no individual controls)
    foreach dv in first_pref n_apps recent yrs_hs repeat {
        quietly reghdfe `dv' `terms' `cpt' if dl, absorb(`fe`s'') vce(cluster pt)
        postdl `P' T2 all `s' `dv'
    }

    * T3: program-specific linear trends
    quietly reghdfe y_program `terms' `ctrl' `cpt' if dl, ///
        absorb(`fe`s'' programs#c.ao_proceso) vce(cluster pt)
    postdl `P' T3 all `s' y_program

    * T4: seats in t-1 when seats fall from t-1 to t
    capture drop down Zm1_dn
    gen byte down = Z10 < Zm1 if dl
    gen double Zm1_dn = Zm1 * down
    quietly reghdfe y_program `terms' Zm1_dn down `ctrl' `cpt' if dl, ///
        absorb(`fe`s'') vce(cluster pt)
    postdl `P' T4 all `s' y_program
    post `P' ("T4") ("dn_int") (`s') ("y_program") (-1) (_b[Zm1_dn]) (_se[Zm1_dn]) ///
        (2 * ttail(e(df_r), abs(_b[Zm1_dn] / _se[Zm1_dn]))) (e(N))
    quietly lincom Zm1 + Zm1_dn
    post `P' ("T4") ("dn_tot") (`s') ("y_program") (-1) (r(estimate)) (r(se)) ///
        (2 * ttail(e(df_r), abs(r(estimate) / r(se)))) (e(N))
    di as result "T4 s`s': t-1 when seats do not fall " %7.3f _b[Zm1] ///
        "; when they fall " %7.3f r(estimate) " (" %6.3f r(se) ")"

    * T5: by program size, selectivity, CRUCH
    foreach g in big sel cruch {
        forvalues v = 0/1 {
            quietly reghdfe y_program `terms' `ctrl' `cpt' if dl & g_`g' == `v', ///
                absorb(`fe`s'') vce(cluster pt)
            postdl `P' T5 `g'`v' `s' y_program
        }
    }
}
postclose `P'

use `res', clear
export delimited using "$im_out/tables/im_d5_tm1_mechanisms.csv", replace
list test grp spec dv b se p if k == -1, sepby(test) noobs abbreviate(10)

di as result "57_design5_tm1_mechanisms.do finished."
