/**********************************************************************
* 59_design5_psu_quantiles.do
*
* 2026-11-24 meeting (Emilio, issue #10): graduation is likely
* non-linear in PSU, so re-run the main 2SLS controlling for PSU
* quantiles (5 or 10) instead of the linear score. The balance with
* PSU quantiles held fixed is in 59b.
*
*   PSU control: dummies for quintiles or deciles of PSU language+math
*     within each admission year (missing PSU: own category), replacing
*     the linear score (and its missing indicator)
*   2SLS (as 50 via 48t): Y_i = b n_pt + x_i'b2 + [c_pt] + FE + phi_ROL,
*     n_pt instrumented by Z_pt; Y = graduation within 8 years from the
*     enrolled program, any university, any HE (pp per ten entrants)
*   ROL FE: main, first three preferences, set of programs, each on its
*     own non-singleton sample; specifications (a), (b), (c)
*   Linear-PSU benchmarks are read from 48t, not re-estimated.
*   SE: clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_psu_quantiles.tex, im_d5_psu_quantiles.csv
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
*         output/inframarginal/tables/im_d5_2sls_all_rol_controls.csv (48t)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

capture program drop stars
program define stars
    args p name
    c_local `name' = cond(`p' < 0.01, "\sym{***}", cond(`p' < 0.05, "\sym{**}", cond(`p' < 0.10, "\sym{*}", "")))
end

/**********************************************************************
* 1. Sample, outcomes, controls
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
merge m:1 codigo_carrera_harmonized ao_proceso ///
    using "$processed/program_year_controls_2007_2016.dta", ///
    keep(master match) gen(_m_ctrl)

egen long pt         = group(program_id_rank_analysis ao_proceso)
egen long programs   = group(program_id_rank_analysis)
egen long uni_year   = group(sigla_universidad ao_proceso)
egen long field_year = group(field ao_proceso)
gen double y_program = 100 * graduates_enrolled_program_8y
gen double y_uni     = 100 * graduates_uni_8y
gen double y_he      = 100 * graduates_he_8y

* PSU quantiles within year; missing PSU -> own category (0)
foreach q in 5 10 {
    gen byte psu_q`q' = 0
    forvalues y = 2007/2016 {
        quietly xtile tmp = psu_lm if ao_proceso == `y', nq(`q')
        quietly replace psu_q`q' = tmp if ao_proceso == `y' & !missing(tmp)
        drop tmp
    }
}
tab psu_q10, missing

* individual controls other than PSU (as 50)
local ctrl_np ""
foreach v in nem female priv mun {
    gen double c_`v' = cond(missing(`v'), 0, `v')
    gen byte   m_`v' = missing(`v')
    local ctrl_np "`ctrl_np' c_`v' m_`v'"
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
local fe1 "programs ao_proceso"
local fe2 "programs ao_proceso"
local fe3 "programs uni_year field_year"
local cp1 ""
local cp2 "`cpt'"
local cp3 "`cpt'"

/**********************************************************************
* 2. Estimation
**********************************************************************/

tempname P
tempfile res
postfile `P' str6 rol byte spec str4 psu str12 outcome double(b se p F) long N using `res', replace
foreach r in top1u top3 set {
    forvalues s = 1/3 {
        local fe "`fe`s'' rol_`r'"
        foreach q in 5 10 {
            foreach y in program uni he {
                quietly ivreghdfe y_`y' (N_total_enter = Z_total_cupos) `ctrl_np' ///
                    i.psu_q`q' `cp`s'', absorb(`fe') cluster(pt)
                local b  = _b[N_total_enter]
                local se = _se[N_total_enter]
                post `P' ("`r'") (`s') ("q`q'") ("iv_`y'") (10 * `b') (10 * `se') ///
                    (2 * normal(-abs(`b' / `se'))) (e(widstat)) (e(N))
            }
            di as result "`r' s`s' q`q' done"
        }
    }
}
postclose `P'

/**********************************************************************
* 3. Linear-PSU benchmarks (48t)
**********************************************************************/

preserve
    import delimited using "$im_out/tables/im_d5_2sls_all_rol_controls.csv", clear case(preserve)
    keep if inlist(rol, "top1u", "top3", "set")
    gen str12 outcome2 = "iv_" + outcome
    keep rol spec outcome2 iv ivse ivp F N
    rename (outcome2 iv ivse ivp) (outcome b se p)
    gen str4 psu = "lin"
    tempfile lin
    save `lin'
restore

use `res', clear
append using `lin'
gen byte k = 3 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec
export delimited using "$im_out/tables/im_d5_psu_quantiles.csv", replace

/**********************************************************************
* 4. Table: rows = outcome x PSU control; columns = ROL x spec
**********************************************************************/

capture program drop cell
program define cell
    args v o q k
    quietly summarize `v' if outcome == "`o'" & psu == "`q'" & k == `k'
    c_local val = r(mean)
end

local l_iv_program "Graduation, enrolled program"
local l_iv_uni     "Graduation, any university"
local l_iv_he      "Graduation, any higher education"
local l_lin "\quad PSU linear"
local l_q5  "\quad PSU quintiles"
local l_q10 "\quad PSU deciles"

file open T using "$im_out/tables/im_d5_psu_quantiles.tex", write replace
file write T "\begin{tabular}{l*{9}{c}}" _n "\toprule" _n
file write T "ROL FE & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
file write T "\cmidrule(lr){2-4}\cmidrule(lr){5-7}\cmidrule(lr){8-10}" _n
file write T _dup(3) " & (a) & (b) & (c)" " \\" _n
file write T "Program-year controls" _dup(3) " & -- & Yes & Yes" " \\" _n
file write T "Time FE" _dup(3) " & Year & Year & U, F \(\times\) yr" " \\" _n "\midrule" _n
file write T "\multicolumn{10}{l}{\textit{2SLS, pp per ten entrants}} \\" _n
foreach o in iv_program iv_uni iv_he {
    if "`o'" != "iv_program" file write T "\addlinespace" _n
    file write T "`l_`o''" _dup(9) " & " " \\" _n
    foreach q in lin q5 q10 {
        file write T "`l_`q''"
        forvalues k = 1/9 {
            cell b `o' `q' `k'
            local b = `val'
            cell p `o' `q' `k'
            stars `val' st
            file write T " & " %6.3f (`b') "`st'"
        }
        file write T " \\" _n " "
        forvalues k = 1/9 {
            cell se `o' `q' `k'
            file write T " & (" %5.3f (`val') ")"
        }
        file write T " \\" _n
    }
}
file write T "\midrule" _n "Students"
forvalues k = 1/9 {
    cell N iv_program q5 `k'
    file write T " & " %9.0fc (`val')
}
file write T " \\" _n "\bottomrule" _n "\end{tabular}" _n
file close T

list rol spec psu outcome b se if rol == "top1u", sepby(outcome) noobs abbreviate(8)
di as result "59_design5_psu_quantiles.do finished."
