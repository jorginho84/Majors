/**********************************************************************
* 56_design5_balance_cpt_onebyone.do
*
* 2026-11-24 meeting (issue #10): which program-year control (c_pt)
* drives the improvement in balance? Balance regressions of 51 (spec.
* (a) -> (b)), adding the controls one at a time and dropping them one
* at a time from the full set:
*
*   x_i = g Z_pt/10 + [subset of c_pt] + phi_p + phi_t + phi_ROL(i) + u_i
*
*   x    : predicted graduation from all covariates (yhat, as 51: PSU,
*          NEM, female, private-paid, municipal, private-subsidized, BEA,
*          applications in the ROL); NEM; PSU
*   c_pt : 10 variables, each with its missing indicator (missing -> 0):
*          demand in t-1 (log applicants, log first-preference
*          applicants, log waiting list, mean score of first-preference
*          applicants); accreditation and tuition in t (share in
*          accredited program, share in accredited institution, years of
*          institutional accreditation, log median tuition, share in day
*          programs, formal duration)
*   rows : none (= 51 s3, spec. (a)); + each variable alone; + demand
*          block; + accreditation/tuition block; all (= 51 s4, spec.
*          (b)); all but each variable
*   ROL  : main (1st preference + set of universities), first three
*          preferences, set of programs; each on its own non-singleton
*          sample (as 51)
*   SE   : clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_balance_cpt_onebyone.tex (all rows), im_d5_balance_cpt_onebyone.csv
*   im_d5_balance_cpt_add.tex  (deck: none, one at a time, blocks, all)
*   im_d5_balance_cpt_drop.tex (deck: none, all, all but one)
*   im_d5_balance_cpt_key.tex  (deck: key rows of the above)
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
*         $psu_raw/A_INSCRITOS_PUNTAJES_PSU_YYYY_PRIV_MRUN.csv (BEA)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"
cap mkdir "$im_out/tables"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

capture program drop stars
program define stars
    args p name
    c_local `name' = cond(`p' < 0.01, "\sym{***}", cond(`p' < 0.05, "\sym{**}", cond(`p' < 0.10, "\sym{*}", "")))
end

/**********************************************************************
* 1. BEA (as 51)
**********************************************************************/

tempfile ses
forvalues y = 2007/2016 {
    import delimited "$psu_raw/A_INSCRITOS_PUNTAJES_PSU_`y'_PRIV_MRUN.csv", ///
        delimiter(";") varnames(1) clear encoding(windows-1252) ///
        stringcols(_all)
    rename *, lower
    keep mrun bea
    destring mrun, replace force
    gen int ao_proceso = `y'
    if `y' > 2007 append using `ses'
    save `ses', replace
}
drop if missing(mrun)
duplicates drop mrun ao_proceso, force
gen byte bea_ = strtrim(bea) == "BEA"
drop bea
rename bea_ bea
save `ses', replace

/**********************************************************************
* 2. Sample, index and controls (as 51)
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
merge m:1 mrun ao_proceso using `ses', keep(master match) nogen
merge m:1 codigo_carrera_harmonized ao_proceso ///
    using "$processed/program_year_controls_2007_2016.dta", ///
    keep(master match) gen(_m_ctrl)

egen long pt       = group(program_id_rank_analysis ao_proceso)
egen long programs = group(program_id_rank_analysis)
gen double y_program = 100 * graduates_enrolled_program_8y
gen double Z10 = Z_total_cupos / 10
gen byte subv  = dep == 3 if !missing(dep)
foreach x in female priv mun subv bea {
    replace `x' = 100 * `x'
}
quietly reg y_program psu_lm nem female priv mun subv bea n_apps
predict double yhat if e(sample)

local vars "ld_apps_l1 ld_apps1_l1 ld_wait_l1 d_score1_l1 m_acred_carr m_acred_inst m_acred_inst_years m_ltuition m_diurno m_duration"
local c_all ""
local c_dem ""
local c_acc ""
local j = 0
foreach v of local vars {
    local ++j
    gen byte mi_`v' = missing(`v')
    quietly summarize mi_`v'
    replace `v' = 0 if mi_`v'
    local cv_`v' "`v'"
    if r(max) > 0 local cv_`v' "`v' mi_`v'"
    local c_all "`c_all' `cv_`v''"
    if `j' <= 4 local c_dem "`c_dem' `cv_`v''"
    else        local c_acc "`c_acc' `cv_`v''"
}

* row sets: name -> controls
local rows "none"
local ctl_none ""
foreach v of local vars {
    local rows "`rows' add_`v'"
    local ctl_add_`v' "`cv_`v''"
}
local rows "`rows' blk_dem blk_acc all"
local ctl_blk_dem "`c_dem'"
local ctl_blk_acc "`c_acc'"
local ctl_all "`c_all'"
foreach v of local vars {
    local rows "`rows' drop_`v'"
    local ctl_drop_`v' : list c_all - cv_`v'
}

/**********************************************************************
* 3. Estimation
**********************************************************************/

foreach r in top1u top3 set {
    quietly reghdfe yhat Z10, absorb(programs ao_proceso rol_`r')
    gen byte s_`r' = e(sample)
}

tempname P
tempfile res
postfile `P' str6 rol str32 row str8 x double(b se p) long N using `res', replace
foreach r in top1u top3 set {
    foreach rw of local rows {
        foreach x in yhat nem psu_lm {
            quietly reghdfe `x' Z10 `ctl_`rw'' if s_`r', ///
                absorb(programs ao_proceso rol_`r') vce(cluster pt)
            local b  = _b[Z10]
            local se = _se[Z10]
            post `P' ("`r'") ("`rw'") ("`x'") (`b') (`se') ///
                (2 * ttail(e(df_r), abs(`b' / `se'))) (e(N))
        }
        di as result "`r' `rw' done"
    }
}
postclose `P'

use `res', clear
export delimited using "$im_out/tables/im_d5_balance_cpt_onebyone.csv", replace

/**********************************************************************
* 4. Table: rows = control sets; columns = (index, NEM, PSU) x ROL
**********************************************************************/

capture program drop cell
program define cell
    args v r rw x
    quietly summarize `v' if rol == "`r'" & row == "`rw'" & x == "`x'"
    c_local val = r(mean)
end

local l_ld_apps_l1         "Log applicants, \(t-1\)"
local l_ld_apps1_l1        "Log first-preference applicants, \(t-1\)"
local l_ld_wait_l1         "Log waiting list, \(t-1\)"
local l_d_score1_l1        "Mean score, first-pref.\ applicants, \(t-1\)"
local l_m_acred_carr       "Share in accredited program"
local l_m_acred_inst       "Share in accredited institution"
local l_m_acred_inst_years "Years of institutional accreditation"
local l_m_ltuition         "Log median tuition"
local l_m_diurno           "Share in day programs"
local l_m_duration         "Formal duration"

* full table (report) and two halves for the deck: adding controls
* (none, one at a time, blocks, all) and dropping them (none, all, all
* but one)
local rows_add ""
local rows_drop "none all"
foreach rw of local rows {
    if substr("`rw'", 1, 5) != "drop_" local rows_add "`rows_add' `rw'"
    else local rows_drop "`rows_drop' `rw'"
}
local fn_full "im_d5_balance_cpt_onebyone"
local fn_add  "im_d5_balance_cpt_add"
local fn_drop "im_d5_balance_cpt_drop"
local fn_key  "im_d5_balance_cpt_key"
local rr_full "`rows'"
local rr_add  "`rows_add'"
local rr_drop "`rows_drop'"
local rr_key  "none add_ld_apps_l1 add_ld_apps1_l1 add_ld_wait_l1 add_d_score1_l1 add_m_acred_inst_years blk_dem blk_acc all drop_m_acred_inst_years"
foreach tb in full add drop key {
    file open T using "$im_out/tables/`fn_`tb''.tex", write replace
    file write T "\begin{tabular}{l*{9}{c}}" _n "\toprule" _n
    file write T "ROL FE & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
    file write T "\cmidrule(lr){2-4}\cmidrule(lr){5-7}\cmidrule(lr){8-10}" _n
    file write T "Outcome" _dup(3) " & Index & NEM & PSU" " \\" _n "\midrule" _n
    foreach rw of local rr_`tb' {
        if "`rw'" == "none" local lab "None (program, year, ROL FE)"
        else if "`rw'" == "blk_dem" local lab "\addlinespace Demand block (\(t-1\), 4 variables)"
        else if "`rw'" == "blk_acc" local lab "Accreditation and tuition block (6 variables)"
        else if "`rw'" == "all" local lab "\textbf{All 10}"
        else if substr("`rw'", 1, 4) == "add_" {
            local v = substr("`rw'", 5, .)
            local lab "\quad + `l_`v''"
        }
        else {
            local v = substr("`rw'", 6, .)
            local lab "\quad All but: `l_`v''"
        }
        if "`rw'" == "add_ld_apps_l1" file write T "\addlinespace" _n "\multicolumn{10}{l}{\textit{One at a time}} \\" _n
        if "`rw'" == "drop_ld_apps_l1" | ("`tb'" == "key" & "`rw'" == "drop_m_acred_inst_years") ///
            file write T "\addlinespace" _n "\multicolumn{10}{l}{\textit{All but one}} \\" _n
        file write T "`lab'"
        foreach r in top1u top3 set {
            foreach x in yhat nem psu_lm {
                cell b `r' `rw' `x'
                local b = `val'
                cell p `r' `rw' `x'
                stars `val' st
                file write T " & " %6.3f (`b') "`st'"
            }
        }
        file write T " \\" _n
    }
    file write T "\bottomrule" _n "\end{tabular}" _n
    file close T
}

list rol row x b se if x == "yhat", sepby(rol) noobs abbreviate(12)
di as result "56_design5_balance_cpt_onebyone.do finished."
