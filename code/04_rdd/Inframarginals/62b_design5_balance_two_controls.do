/**********************************************************************
* 62b_design5_balance_two_controls.do
*
* Design V (issue #10): the full balance table of the deck (51) with the
* two program-year controls that matter (62) instead of all ten:
* log applicants to the program in t-1 and years of institutional
* accreditation (missing -> 0 plus indicator).
*
*   x_i = g Z_pt/10 + [c2_pt] + phi_p + [phi_t | phi_u(p)t + phi_f(p)t]
*         + phi_ROL(i) + u_i
*   x    : private-paid, municipal, private-subsidized school, PSU, NEM,
*          BEA, female, applications in the ROL; predicted graduation
*          from all covariates; predicted graduation from all but PSU,
*          with PSU (linear, missing indicator) held fixed (as 51)
*   columns, by ROL FE (main, first three, program set; each on its own
*          non-singleton sample, as 51): (a) program + year + ROL FE,
*          no program-year controls (read from 51, spec s3); (b) + the
*          two controls; (c) (b) with university x year and field x year
*          FE instead of year FE
*   SE   : clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_balance_two_controls.tex / .csv
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
*         $psu_raw/A_INSCRITOS_PUNTAJES_PSU_YYYY_PRIV_MRUN.csv (BEA)
*         im_d5_balance_rolctrl.csv (51)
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
* 2. Sample, indices and controls (as 51)
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
merge m:1 mrun ao_proceso using `ses', keep(master match) nogen
merge m:1 codigo_carrera_harmonized ao_proceso ///
    using "$processed/program_year_controls_2007_2016.dta", ///
    keep(master match) gen(_m_ctrl)

egen long pt         = group(program_id_rank_analysis ao_proceso)
egen long programs   = group(program_id_rank_analysis)
egen long uni_year   = group(sigla_universidad ao_proceso)
egen long field_year = group(field ao_proceso)
gen double y_program = 100 * graduates_enrolled_program_8y
gen double Z10 = Z_total_cupos / 10
gen byte subv  = dep == 3 if !missing(dep)
foreach x in female priv mun subv bea {
    replace `x' = 100 * `x'
}
quietly reg y_program psu_lm nem female priv mun subv bea n_apps
predict double yhat if e(sample)
quietly reg y_program nem female priv mun subv bea n_apps
predict double yhat_np if e(sample)
gen byte   psu_m = missing(psu_lm)
gen double psu_c = cond(psu_m, 0, psu_lm)

local c2 ""
foreach v in ld_apps_l1 m_acred_inst_years {
    gen byte mi_`v' = missing(`v')
    quietly summarize mi_`v'
    replace `v' = 0 if mi_`v'
    local c2 "`c2' `v'"
    if r(max) > 0 local c2 "`c2' mi_`v'"
}

/**********************************************************************
* 3. Estimation: (b) and (c) with the two controls
**********************************************************************/

local xs "priv mun subv psu_lm nem bea female n_apps yhat yhat_np"
foreach r in top1u top3 set {
    quietly reghdfe yhat Z10, absorb(programs ao_proceso rol_`r')
    gen byte s_`r' = e(sample)
}
local fe4 "programs ao_proceso"
local fe5 "programs uni_year field_year"

tempname P
tempfile res
postfile `P' str6 rol str3 spec str8 x double(b se p mean) long N using `res', replace
foreach r in top1u top3 set {
    foreach c in 4 5 {
        foreach x of local xs {
            local cx = cond("`x'" == "yhat_np", "psu_c psu_m", "")
            quietly reghdfe `x' Z10 `cx' `c2' if s_`r', absorb(`fe`c'' rol_`r') vce(cluster pt)
            local b  = _b[Z10]
            local se = _se[Z10]
            local df = e(df_r)
            local N  = e(N)
            quietly summarize `x' if s_`r'
            post `P' ("`r'") ("s`c'") ("`x'") (`b') (`se') (2 * ttail(`df', abs(`b' / `se'))) (r(mean)) (`N')
        }
        di as result "`r' s`c' done"
    }
}
postclose `P'

* (a) from 51
import delimited using "`T'/im_d5_balance_rolctrl.csv", clear case(preserve)
keep if inlist(rol, "top1u", "top3", "set") & spec == "s3"
append using `res'
export delimited using "`T'/im_d5_balance_two_controls.csv", replace

/**********************************************************************
* 4. Table (format of 51)
**********************************************************************/

local lab_priv    "Private-paid school (\%)"
local lab_mun     "Municipal school (\%)"
local lab_subv    "Private-subsidized school (\%)"
local lab_psu_lm  "PSU language+math (points)"
local lab_nem     "NEM (points)"
local lab_bea     "BEA, top 10\% of own school (\%)"
local lab_female  "Female (\%)"
local lab_n_apps  "Applications in the ROL (number)"
local lab_yhat    "Predicted graduation, all covariates (\%)"
local lab_yhat_np "Predicted grad., all but PSU, PSU fixed (\%)"

capture program drop putcell
program define putcell
    args h r s x
    quietly summarize se if rol == "`r'" & spec == "`s'" & x == "`x'"
    if r(N) == 0 | r(mean) == 0 | missing(r(mean)) {
        file write `h' " & --"
        exit
    }
    quietly summarize p if rol == "`r'" & spec == "`s'" & x == "`x'"
    local st = cond(r(mean) < 0.01, "\sym{***}", cond(r(mean) < 0.05, "\sym{**}", cond(r(mean) < 0.10, "\sym{*}", "")))
    quietly summarize b if rol == "`r'" & spec == "`s'" & x == "`x'"
    file write `h' " & " %6.3f (r(mean)) "`st'"
end
capture program drop putse
program define putse
    args h r s x
    quietly summarize se if rol == "`r'" & spec == "`s'" & x == "`x'"
    if r(N) == 0 | r(mean) == 0 | missing(r(mean)) {
        file write `h' " & "
        exit
    }
    file write `h' " & (" %5.3f (r(mean)) ")"
end

file open Tt using "`T'/im_d5_balance_two_controls.tex", write replace
file write Tt "\begin{tabular}{lc*{9}{c}}" _n "\toprule" _n
file write Tt "ROL FE & & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
file write Tt "\cmidrule(lr){3-5}\cmidrule(lr){6-8}\cmidrule(lr){9-11}" _n " & Mean"
forvalues k = 1/9 {
    file write Tt " & (`k')"
}
file write Tt " \\" _n
file write Tt "Program-year controls & " _dup(3) " & -- & Two & Two" " \\" _n
file write Tt "Time FE & " _dup(3) " & Year & Year & U, F \(\times\) yr" " \\" _n "\midrule" _n
foreach x of local xs {
    if "`x'" == "priv"   file write Tt "\multicolumn{11}{l}{\textit{Panel A. Socioeconomic proxies}} \\" _n
    if "`x'" == "psu_lm" file write Tt "\addlinespace" _n "\multicolumn{11}{l}{\textit{Panel B. Achievement and other predetermined}} \\" _n
    if "`x'" == "yhat"   file write Tt "\addlinespace" _n "\multicolumn{11}{l}{\textit{Joint tests}} \\" _n
    quietly summarize mean if rol == "top1u" & spec == "s3" & x == "`x'"
    file write Tt "`lab_`x''" " & " %6.2f (r(mean))
    foreach r in top1u top3 set {
        foreach s in s3 s4 s5 {
            putcell Tt `r' `s' `x'
        }
    }
    file write Tt " \\" _n " & "
    foreach r in top1u top3 set {
        foreach s in s3 s4 s5 {
            putse Tt `r' `s' `x'
        }
    }
    file write Tt " \\" _n
}
file write Tt "\midrule" _n "Students & "
foreach r in top1u top3 set {
    foreach s in s3 s4 s5 {
        quietly summarize N if rol == "`r'" & spec == "`s'" & x == "yhat"
        file write Tt " & " %9.0fc (r(mean))
    }
}
file write Tt " \\" _n "\bottomrule" _n "\end{tabular}" _n
file close Tt

di as result "62b_design5_balance_two_controls.do finished."
