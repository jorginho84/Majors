/**********************************************************************
* 59c_design5_balance_index_psu_quantiles.do
*
* 2026-11-24 meeting (Emilio, issue #10): graduation is likely
* non-linear in PSU, so the balance index (predicted graduation) may be
* mis-weighted when it is linear in PSU. Rebuild the index with PSU
* quintile or decile dummies as predictors and re-run its balance
* regression (the "predicted graduation, all covariates" row of 51, no
* PSU control). 59b changes the PSU control; this changes the index.
*
*   index : OLS of graduation within 8 years from the enrolled program
*           (pp) on PSU [linear | quintile dummies | decile dummies],
*           NEM, female, private-paid, municipal, private-subsidized,
*           BEA, applications in the ROL; fitted value. Same students as
*           51 (PSU not missing); quantiles within admission year.
*   balance: index_i = g Z_pt/10 + [c_pt] + FE + phi_ROL(i) + u_i
*   samples: each ROL on its own non-singleton sample (as 51)
*   specifications: (a) program + year + ROL FE; (b) (a) + demand in
*           t-1, accreditation and tuition; (c) (b) with university x
*           year and field x year FE (51 s3-s5)
*   SE    : clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_balance_index_psuq.tex, im_d5_balance_index_psuq.csv
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
*         $psu_raw/A_INSCRITOS_PUNTAJES_PSU_YYYY_PRIV_MRUN.csv (BEA)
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
* 1. BEA (as 51)
**********************************************************************/

tempfile ses
forvalues y = 2007/2016 {
    import delimited "$psu_raw/A_INSCRITOS_PUNTAJES_PSU_`y'_PRIV_MRUN.csv", ///
        delimiter(";") varnames(1) clear encoding(windows-1252) stringcols(_all)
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

* PSU quantiles within year (PSU not missing)
foreach q in 5 10 {
    gen byte psu_q`q' = .
    forvalues y = 2007/2016 {
        quietly xtile tmp = psu_lm if ao_proceso == `y', nq(`q')
        quietly replace psu_q`q' = tmp if ao_proceso == `y' & !missing(tmp)
        drop tmp
    }
}

local others "nem female priv mun subv bea n_apps"
reg y_program psu_lm `others'
predict double idx_lin if e(sample)
local r2_lin = e(r2)
reg y_program i.psu_q5 `others' if !missing(psu_lm)
predict double idx_q5 if e(sample)
local r2_q5 = e(r2)
reg y_program i.psu_q10 `others' if !missing(psu_lm)
predict double idx_q10 if e(sample)
local r2_q10 = e(r2)
di as result "R2 of the index regression: linear " %6.4f `r2_lin' ///
    "  quintiles " %6.4f `r2_q5' "  deciles " %6.4f `r2_q10'
corr idx_lin idx_q5 idx_q10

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
* 3. Estimation
**********************************************************************/

* non-singleton samples as 51 (index with linear PSU)
foreach r in top1u top3 set {
    quietly reghdfe idx_lin Z10, absorb(programs ao_proceso rol_`r')
    gen byte s_`r' = e(sample)
}

tempname P
tempfile res
postfile `P' str6 rol byte spec str4 psu double(b se p mean r2) long N using `res', replace
foreach r in top1u top3 set {
    forvalues s = 1/3 {
        local fe "`fe`s'' rol_`r'"
        foreach q in lin q5 q10 {
            quietly reghdfe idx_`q' Z10 `cp`s'' if s_`r', absorb(`fe') vce(cluster pt)
            local b  = _b[Z10]
            local se = _se[Z10]
            local df = e(df_r)
            local N  = e(N)
            quietly summarize idx_`q' if s_`r'
            post `P' ("`r'") (`s') ("`q'") (`b') (`se') ///
                (2 * ttail(`df', abs(`b' / `se'))) (r(mean)) (`r2_`q'') (`N')
        }
        di as result "`r' s`s' done"
    }
}
postclose `P'

use `res', clear
gen byte k = 3 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec
export delimited using "$im_out/tables/im_d5_balance_index_psuq.csv", replace

/**********************************************************************
* 4. Table: rows = index (PSU linear, quintiles, deciles); columns = ROL x spec
**********************************************************************/

capture program drop cell
program define cell
    args v q k
    quietly summarize `v' if psu == "`q'" & k == `k'
    c_local val = r(mean)
end

local l_lin "PSU linear"
local l_q5  "PSU quintiles"
local l_q10 "PSU deciles"

file open T using "$im_out/tables/im_d5_balance_index_psuq.tex", write replace
file write T "\begin{tabular}{lc*{9}{c}}" _n "\toprule" _n
file write T "ROL FE & & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
file write T "\cmidrule(lr){3-5}\cmidrule(lr){6-8}\cmidrule(lr){9-11}" _n
file write T "Index built with & \(R^2\)" _dup(3) " & (a) & (b) & (c)" " \\" _n
file write T "Program-year controls &" _dup(3) " & -- & Yes & Yes" " \\" _n
file write T "Time FE &" _dup(3) " & Year & Year & U, F \(\times\) yr" " \\" _n "\midrule" _n
file write T "\multicolumn{11}{l}{\textit{Predicted graduation, all covariates (\%), per ten seats}} \\" _n
foreach q in lin q5 q10 {
    cell r2 `q' 1
    file write T "`l_`q''" " & " %5.3f (`val')
    forvalues k = 1/9 {
        cell b `q' `k'
        local b = `val'
        cell p `q' `k'
        stars `val' st
        file write T " & " %6.3f (`b') "`st'"
    }
    file write T " \\" _n " & "
    forvalues k = 1/9 {
        cell se `q' `k'
        file write T " & (" %5.3f (`val') ")"
    }
    file write T " \\" _n
}
file write T "\midrule" _n "Students & "
forvalues k = 1/9 {
    cell N lin `k'
    file write T " & " %9.0fc (`val')
}
file write T " \\" _n "\bottomrule" _n "\end{tabular}" _n
file close T

list rol spec psu b se N, sepby(rol) noobs abbreviate(8)
di as result "59c_design5_balance_index_psu_quantiles.do finished."
