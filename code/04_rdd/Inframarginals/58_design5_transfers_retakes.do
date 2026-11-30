/**********************************************************************
* 58_design5_transfers_retakes.do
*
* Design V (issue #10; 2026-11-24 meeting): does a larger entering
* cohort make inframarginal students switch programs or retake the PSU?
* Same 2SLS as the results slide (50, via 48t), with the outcomes of
* 02_build/22:
*
*   n_pt = a Z_pt + x_i'a2 + [c_pt] + psi_p + [psi_t | psi_u(p)t +
*          psi_f(p)t] + psi_ROL(i) + nu
*   Y_i  = b n_pt + ...                                       (2SLS)
*
*   Y (pp): switched program in t+1 (any, internal = same institution,
*           external = other institution); not enrolled in t+1;
*           switched program in t+1 or t+2; not enrolled in t+1 nor
*           t+2; took the PSU (valid score: language-math and an elective) in t+1; in t+1 or t+2;
*           registered for the PSU in t+1 or t+2 (the RDD definition)
*           Enrollment outcomes need the origin program in the MINEDUC
*           enrollment of t (02_build/22).
*   ROL FE : main (1st preference + set of universities), first three
*            preferences, set of programs; each on its own non-singleton
*            sample
*   specifications: (a) program + year FE; (b) + demand in t-1,
*            accreditation and tuition; (c) (b) with university x year
*            and field x year FE
*   x    : PSU, NEM, female, private-paid, municipal, missing indicators
*   units: first stage, entrants per seat; 2SLS, pp per ten entrants
*   SE   : clustered by program-year; KP F
*
* Outputs (output/inframarginal/tables/):
*   im_d5_transfers_retakes.tex / .csv
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/design5_transfers_retakes_2007_2016.dta (02_build/22)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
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
* 1. Sample (as 54)
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
isid mrun
merge 1:1 mrun ao_proceso using "$processed/design5_transfers_retakes_2007_2016.dta", ///
    keep(master match) nogen
merge m:1 codigo_carrera_harmonized ao_proceso ///
    using "$processed/program_year_controls_2007_2016.dta", ///
    keep(master match) gen(_m_ctrl)

egen long pt         = group(program_id_rank_analysis ao_proceso)
egen long programs   = group(program_id_rank_analysis)
egen long uni_year   = group(sigla_universidad ao_proceso)
egen long field_year = group(field ao_proceso)

local ys "switch_1 switch_int_1 switch_ext_1 out_1 switch_2y out_2y retake_1 retake_2y reg_2y"
foreach y of local ys {
    gen double y_`y' = 100 * `y'
}

local ctrl ""
foreach v in psu_lm nem female priv mun {
    gen byte m_`v' = missing(`v')
    replace `v' = 0 if missing(`v')
    local ctrl "`ctrl' `v' m_`v'"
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
local ct1 "`ctrl'"
local ct2 "`ctrl' `cpt'"
local ct3 "`ctrl' `cpt'"

/**********************************************************************
* 2. Estimation
**********************************************************************/

tempname P
tempfile res
postfile `P' str8 rol byte spec str14 outcome ///
    double(fs fsse fsp iv ivse ivp F ym) long(N npt) using `res', replace
foreach r in top1u top3 set {
    forvalues s = 1/3 {
        local fe "`fe`s'' rol_`r'"
        quietly reghdfe N_total_enter Z_total_cupos `ct`s'', absorb(`fe') vce(cluster pt)
        local fs   = _b[Z_total_cupos]
        local fsse = _se[Z_total_cupos]
        local fsp  = 2 * ttail(e(df_r), abs(`fs' / `fsse'))
        foreach y of local ys {
            quietly ivreghdfe y_`y' (N_total_enter = Z_total_cupos) `ct`s'', ///
                absorb(`fe') cluster(pt)
            local iv   = _b[N_total_enter]
            local ivse = _se[N_total_enter]
            local F    = e(widstat)
            local N    = e(N)
            tempvar es
            gen byte `es' = e(sample)
            quietly summarize y_`y' if `es'
            local ym = r(mean)
            quietly distinct pt if `es'
            local npt = r(ndistinct)
            drop `es'
            post `P' ("`r'") (`s') ("`y'") (`fs') (`fsse') (`fsp') ///
                (`iv') (`ivse') (2 * normal(-abs(`iv' / `ivse'))) (`F') (`ym') (`N') (`npt')
            di as result "`r' s`s' `y': 2SLS x10 " %8.4f 10*`iv' " (" %7.4f 10*`ivse' ///
                ")  F=" %7.1f `F' "  N=" `N' "  mean " %6.2f `ym'
        }
    }
}
* robustness (csv only): main ROL, switch outcomes, origin found by the
* DEMRE code only (origin_type 1; drops the university + entry-year
* fallback, most of it in 2007-2008 and 2011-2012)
forvalues s = 1/3 {
    local fe "`fe`s'' rol_top1u"
    foreach y in switch_1 switch_int_1 switch_ext_1 out_1 switch_2y {
        quietly ivreghdfe y_`y' (N_total_enter = Z_total_cupos) `ct`s'' if origin_type == 1, ///
            absorb(`fe') cluster(pt)
        local iv   = _b[N_total_enter]
        local ivse = _se[N_total_enter]
        post `P' ("top1u_d") (`s') ("`y'") (.) (.) (.) ///
            (`iv') (`ivse') (2 * normal(-abs(`iv' / `ivse'))) (e(widstat)) (.) (e(N)) (.)
        di as result "top1u (DEMRE origin only) s`s' `y': 2SLS x10 " %8.4f 10*`iv' ///
            " (" %7.4f 10*`ivse' ")  N=" e(N)
    }
}
postclose `P'

use `res', clear
replace iv   = 10 * iv
replace ivse = 10 * ivse
gen byte k = 3 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec
replace k = . if rol == "top1u_d"
sort outcome k
export delimited using "$im_out/tables/im_d5_transfers_retakes.csv", replace

/**********************************************************************
* 3. Table (as 54)
**********************************************************************/

capture program drop cell
program define cell
    args v o k
    quietly summarize `v' if outcome == "`o'" & k == `k'
    c_local val = r(mean)
end

local lab_switch_1     "Switched program, \(t+1\)"
local lab_switch_int_1 "\quad internal (same institution)"
local lab_switch_ext_1 "\quad external (other institution)"
local lab_out_1        "Not enrolled, \(t+1\)"
local lab_switch_2y    "Switched program, \(t+1\) or \(t+2\)"
local lab_out_2y       "Not enrolled, \(t+1\) and \(t+2\)"
local lab_retake_1     "Took the PSU (valid score), \(t+1\)"
local lab_retake_2y    "Took the PSU (valid score), \(t+1\) or \(t+2\)"
local lab_reg_2y       "Registered for the PSU, \(t+1\) or \(t+2\)"

file open T using "$im_out/tables/im_d5_transfers_retakes.tex", write replace
file write T "\begin{tabular}{l*{9}{c}}" _n "\toprule" _n
file write T "ROL FE & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
file write T "\cmidrule(lr){2-4}\cmidrule(lr){5-7}\cmidrule(lr){8-10}" _n
file write T _dup(3) " & (a) & (b) & (c)" " \\" _n
file write T "Program-year controls" _dup(3) " & -- & Yes & Yes" " \\" _n
file write T "Time FE" _dup(3) " & Year & Year & U, F \(\times\) yr" " \\" _n "\midrule" _n
file write T "First stage: \(n_{pt}\) on \(Z_{pt}\)"
forvalues k = 1/9 {
    cell fs switch_1 `k'
    local b = `val'
    cell fsp switch_1 `k'
    stars `val' st
    file write T " & " %5.3f (`b') "`st'"
}
file write T " \\" _n
forvalues k = 1/9 {
    cell fsse switch_1 `k'
    file write T " & (" %5.3f (`val') ")"
}
file write T " \\" _n "Kleibergen--Paap F"
forvalues k = 1/9 {
    cell F switch_1 `k'
    file write T " & " %6.0fc (`val')
}
file write T " \\" _n "\addlinespace" _n
file write T "\multicolumn{10}{l}{2SLS, pp per ten entrants} \\" _n
foreach o of local ys {
    if "`o'" == "retake_1" file write T "\addlinespace" _n
    file write T "`lab_`o''"
    forvalues k = 1/9 {
        cell iv `o' `k'
        local b = `val'
        cell ivp `o' `k'
        stars `val' st
        file write T " & " %6.3f (`b') "`st'"
    }
    file write T " \\" _n
    forvalues k = 1/9 {
        cell ivse `o' `k'
        file write T " & (" %5.3f (`val') ")"
    }
    file write T " \\" _n "\quad \quad Mean (\%)"
    forvalues k = 1/9 {
        cell ym `o' `k'
        file write T " & " %5.1f (`val')
    }
    file write T " \\" _n
}
file write T "\midrule" _n "Students (switch, \(t+1\))"
forvalues k = 1/9 {
    cell N switch_1 `k'
    file write T " & " %9.0fc (`val')
}
file write T " \\" _n "Students (PSU retake)"
forvalues k = 1/9 {
    cell N retake_1 `k'
    file write T " & " %9.0fc (`val')
}
file write T " \\" _n "\bottomrule" _n "\end{tabular}" _n
file close T

list rol spec outcome iv ivse ym N, sepby(outcome) noobs abbreviate(8)
di as result "58_design5_transfers_retakes.do finished."
