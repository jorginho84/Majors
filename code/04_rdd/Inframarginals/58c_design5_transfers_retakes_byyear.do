/**********************************************************************
* 58c_design5_transfers_retakes_byyear.do
*
* Design V (issue #10): the switching and PSU-retake outcomes of 58,
* year by year. Same 2SLS as 58 for the new outcomes of 02_build/22,
* then tables that put them next to those of 58:
*
*   switching (students whose origin program in t is found):
*     t+1     : switched program (58), same institution, other
*               institution (58)
*     t+2     : first switch in t+2 (no switch in t+1), same / other
*               institution (new); switch_1 + switch_new_2 = switch_2y
*     t+1 or t+2: switched program (58)
*     not enrolled: t+1 (58), t+2 (new), neither year (58)
*   PSU (all students): took the PSU in t+1 (58), t+2 (new), t+1 or t+2
*     (58); registered in t+1, t+2 (new), t+1 or t+2 (58)
*
*   2SLS : n_pt instrumented by Z_pt, pp per ten entrants; ROL FE main,
*          first three, program set; specifications (a), (b), (c) as 58;
*          SE clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_transfers_retakes_byyear.csv  new estimates
*   im_d5_switch_byyear.tex             switching, year by year
*   im_d5_psu_retake_byyear.tex         PSU retake and registration
*
* Inputs: as 58 ($processed/design5_transfers_retakes_2007_2016.dta
*         rebuilt by 02_build/22 with the t+2 variables);
*         im_d5_transfers_retakes.csv (58)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"
local T "$im_out/tables"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

/**********************************************************************
* 1. Sample (as 58)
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

* consistency of the decomposition
assert switch_2y == switch_1 + switch_new_2 if !missing(switch_2y, switch_1, switch_new_2)

local ys "switch_new_2 switch_int_new_2 switch_ext_new_2 out_2 retake_2 reg_1 reg_2"
foreach y of local ys {
    gen double y_`y' = 100 * `y'
}
summarize switch_1 switch_new_2 switch_2y out_1 out_2 retake_1 retake_2 retake_2y reg_1 reg_2 reg_2y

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
* 2. Estimation (new outcomes)
**********************************************************************/

tempname P
tempfile res
postfile `P' str8 rol byte spec str16 outcome double(iv ivse ivp F ym) long N using `res', replace
foreach r in top1u top3 set {
    forvalues s = 1/3 {
        local fe "`fe`s'' rol_`r'"
        foreach y of local ys {
            quietly ivreghdfe y_`y' (N_total_enter = Z_total_cupos) `ct`s'', ///
                absorb(`fe') cluster(pt)
            local iv   = 10 * _b[N_total_enter]
            local ivse = 10 * _se[N_total_enter]
            local F    = e(widstat)
            local N    = e(N)
            tempvar es
            gen byte `es' = e(sample)
            quietly summarize y_`y' if `es'
            local ym = r(mean)
            drop `es'
            post `P' ("`r'") (`s') ("`y'") (`iv') (`ivse') (2 * normal(-abs(`iv' / `ivse'))) ///
                (`F') (`ym') (`N')
            di as result "`r' s`s' `y': " %7.3f `iv' " (" %6.3f `ivse' ")  mean " %5.1f `ym'
        }
    }
}
postclose `P'

use `res', clear
export delimited using "`T'/im_d5_transfers_retakes_byyear.csv", replace
tempfile new
save `new'

/**********************************************************************
* 3. Tables: new estimates next to those of 58
**********************************************************************/

import delimited using "`T'/im_d5_transfers_retakes.csv", clear case(preserve) stringcols(1 3)
keep if inlist(rol, "top1u", "top3", "set")
keep rol spec outcome iv ivse ivp ym
append using `new'
gen byte c = 3 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec
isid outcome c

capture program drop head9
program define head9
    args h
    file write `h' "\begin{tabular}{lc*{9}{c}}" _n "\toprule" _n
    file write `h' "ROL FE & & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
    file write `h' "\cmidrule(lr){3-5}\cmidrule(lr){6-8}\cmidrule(lr){9-11}" _n
    file write `h' " & Mean (\%)" _dup(3) " & (a) & (b) & (c)" " \\" _n
    file write `h' "Program-year controls & " _dup(3) " & -- & Yes & Yes" " \\" _n
    file write `h' "Time FE & " _dup(3) " & Year & Year & U, F \(\times\) yr" " \\" _n
end

capture program drop orow
program define orow
    args h o lab
    quietly summarize ym if outcome == "`o'" & c == 1
    file write `h' "`lab'" " & " %4.1f (r(mean))
    forvalues c = 1/9 {
        quietly summarize iv if outcome == "`o'" & c == `c'
        local b = r(mean)
        quietly summarize ivp if outcome == "`o'" & c == `c'
        local st = cond(r(mean) < 0.01, "\sym{***}", cond(r(mean) < 0.05, "\sym{**}", cond(r(mean) < 0.10, "\sym{*}", "")))
        file write `h' " & " %6.3f (`b') "`st'"
    }
    file write `h' " \\" _n " & "
    forvalues c = 1/9 {
        quietly summarize ivse if outcome == "`o'" & c == `c'
        file write `h' " & (" %5.3f (r(mean)) ")"
    }
    file write `h' " \\" _n
end

* switching
file open S using "`T'/im_d5_switch_byyear.tex", write replace
head9 S
file write S "\midrule" _n "\multicolumn{11}{l}{\textit{Switched program in \(t+1\)}} \\" _n
orow S switch_1         "\quad Any"
orow S switch_int_1     "\quad Same institution"
orow S switch_ext_1     "\quad Other institution"
file write S "\midrule" _n "\multicolumn{11}{l}{\textit{First switch in \(t+2\) (no switch in \(t+1\))}} \\" _n
orow S switch_new_2     "\quad Any"
orow S switch_int_new_2 "\quad Same institution"
orow S switch_ext_new_2 "\quad Other institution"
file write S "\midrule" _n
orow S switch_2y        "Switched in \(t+1\) or \(t+2\)"
file write S "\midrule" _n "\multicolumn{11}{l}{\textit{Not enrolled}} \\" _n
orow S out_1            "\quad In \(t+1\)"
orow S out_2            "\quad In \(t+2\)"
orow S out_2y           "\quad In \(t+1\) and \(t+2\)"
file write S "\bottomrule" _n "\end{tabular}" _n
file close S

* PSU
file open R using "`T'/im_d5_psu_retake_byyear.tex", write replace
head9 R
file write R "\midrule" _n "\multicolumn{11}{l}{\textit{Took the PSU (valid score: language-math and at least one elective)}} \\" _n
orow R retake_1  "\quad In \(t+1\)"
orow R retake_2  "\quad In \(t+2\)"
orow R retake_2y "\quad In \(t+1\) or \(t+2\)"
file write R "\midrule" _n "\multicolumn{11}{l}{\textit{Registered for the PSU}} \\" _n
orow R reg_1     "\quad In \(t+1\)"
orow R reg_2     "\quad In \(t+2\)"
orow R reg_2y    "\quad In \(t+1\) or \(t+2\)"
file write R "\bottomrule" _n "\end{tabular}" _n
file close R

di as result "58c_design5_transfers_retakes_byyear.do finished."
