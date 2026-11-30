/**********************************************************************
* 62_design5_two_controls.do
*
* Design V (issue #10): a parsimonious set of program-year controls.
* The one-at-a-time exercise (56) shows that, of the ten c_pt, only the
* log of applicants in t-1 and the years of institutional accreditation
* move the balance; the other eight add nothing (and tuition is set at
* the same time as the seats). Re-run the 2SLS and the balance with
* these two controls only and compare with none and with all ten.
*
*   c2   : ld_apps_l1 (log applicants to the program in t-1) and
*          m_acred_inst_years (years of institutional accreditation),
*          missing -> 0 plus indicator
*   c10  : the ten program-year controls of the results slide
*   time FE: year | university x year + field x year
*
*   2SLS : Y_i = b n_pt + x_i'd + [c] + phi_p + [time FE] + phi_ROL(i)
*          + e_i, n_pt instrumented by Z_pt; Y = graduation within 8
*          years, enrolled program / any university / any higher
*          education, pp per ten entrants; x_i: PSU, NEM, female,
*          private-paid, municipal, missing indicators.
*          Estimated here: c2 with both time FE; no c with university x
*          year + field x year FE. Read from 48s: no c with year FE
*          (spec. (a)) and c10 with both time FE (specs. (b), (c)).
*   balance: x_i = g Z_pt/10 + [c] + phi_p + [time FE] + phi_ROL(i) + u_i;
*          x = predicted graduation from all covariates (as 51/56), NEM,
*          PSU; each ROL on its own non-singleton sample (as 51/56);
*          none / c2 / c10 with both time FE
*   ROL  : main (1st preference + set of universities), first three
*          preferences, set of programs
*   SE   : clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_two_controls_2sls.tex / .csv
*   im_d5_two_controls_balance.tex / .csv
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
*         $psu_raw/A_INSCRITOS_PUNTAJES_PSU_YYYY_PRIV_MRUN.csv (BEA)
*         im_d5_fs_rf_2sls_rol_controls.csv (48s)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"
local T "$im_out/tables"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

capture program drop stars
program define stars
    args p name
    c_local `name' = cond(`p' < 0.01, "\sym{***}", cond(`p' < 0.05, "\sym{**}", cond(`p' < 0.10, "\sym{*}", "")))
end

/**********************************************************************
* 1. BEA (as 51/56)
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
* 2. Sample, index, controls (as 51/56 and 48s)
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
foreach v in program uni he {
    local src = cond("`v'" == "program", "graduates_enrolled_program_8y", "graduates_`v'_8y")
    gen double y_`v' = 100 * `src'
}
gen double Z10 = Z_total_cupos / 10
gen byte subv = dep == 3 if !missing(dep)
foreach x in female priv mun subv bea {
    gen double p_`x' = 100 * `x'
}
quietly reg y_program psu_lm nem p_female p_priv p_mun p_subv p_bea n_apps
predict double yhat if e(sample)

* individual controls for the 2SLS (as 48s: missing -> 0 plus indicator)
local ctrl ""
foreach v in psu_lm nem female priv mun {
    gen double c_`v' = cond(missing(`v'), 0, `v')
    gen byte   m_`v' = missing(`v')
    local ctrl "`ctrl' c_`v' m_`v'"
}

* program-year controls
local vars "ld_apps_l1 ld_apps1_l1 ld_wait_l1 d_score1_l1 m_acred_carr m_acred_inst m_acred_inst_years m_ltuition m_diurno m_duration"
local c10 ""
local c2  ""
foreach v of local vars {
    gen byte mi_`v' = missing(`v')
    quietly summarize mi_`v'
    replace `v' = 0 if mi_`v'
    local cv "`v'"
    if r(max) > 0 local cv "`v' mi_`v'"
    local c10 "`c10' `cv'"
    if inlist("`v'", "ld_apps_l1", "m_acred_inst_years") local c2 "`c2' `cv'"
}
local cs_none ""
local cs_two  "`c2'"
local cs_all  "`c10'"
local fe_yr "programs ao_proceso"
local fe_uf "programs uni_year field_year"

/**********************************************************************
* 3. Balance
**********************************************************************/

foreach r in top1u top3 set {
    quietly reghdfe yhat Z10, absorb(programs ao_proceso rol_`r')
    gen byte s_`r' = e(sample)
}

tempname B
tempfile bal
postfile `B' str6 rol str4 cs str2 fe str8 x double(b se p mean) long N using `bal', replace
foreach r in top1u top3 set {
    foreach fe in yr uf {
        foreach cs in none two all {
            foreach x in yhat nem psu_lm {
                quietly reghdfe `x' Z10 `cs_`cs'' if s_`r', ///
                    absorb(`fe_`fe'' rol_`r') vce(cluster pt)
                local b  = _b[Z10]
                local se = _se[Z10]
                local df = e(df_r)
                local N  = e(N)
                quietly summarize `x' if s_`r'
                post `B' ("`r'") ("`cs'") ("`fe'") ("`x'") (`b') (`se') ///
                    (2 * ttail(`df', abs(`b' / `se'))) (r(mean)) (`N')
            }
            di as result "balance `r' `fe' `cs' done"
        }
    }
}
postclose `B'

/**********************************************************************
* 4. 2SLS (two controls; no controls with U, F x yr)
**********************************************************************/

tempname P
tempfile iv
postfile `P' str6 rol str4 cs str2 fe str8 outcome ///
    double(fs fsse iv ivse ivp F ym) long N using `iv', replace
foreach r in top1u top3 set {
    foreach run in two_yr two_uf none_uf {
        local cs = substr("`run'", 1, strpos("`run'", "_") - 1)
        local fe = substr("`run'", strpos("`run'", "_") + 1, .)
        local fel "`fe_`fe'' rol_`r'"
        quietly reghdfe N_total_enter Z_total_cupos `ctrl' `cs_`cs'', absorb(`fel') vce(cluster pt)
        local fs   = _b[Z_total_cupos]
        local fsse = _se[Z_total_cupos]
        foreach y in program uni he {
            quietly ivreghdfe y_`y' (N_total_enter = Z_total_cupos) `ctrl' `cs_`cs'', ///
                absorb(`fel') cluster(pt)
            local b  = 10 * _b[N_total_enter]
            local se = 10 * _se[N_total_enter]
            local F  = e(widstat)
            local N  = e(N)
            tempvar es
            gen byte `es' = e(sample)
            quietly summarize y_`y' if `es'
            local ym = r(mean)
            drop `es'
            post `P' ("`r'") ("`cs'") ("`fe'") ("`y'") (`fs') (`fsse') ///
                (`b') (`se') (2 * normal(-abs(`b' / `se'))) (`F') (`ym') (`N')
            di as result "2SLS `r' `run' `y': " %7.3f `b' " (" %6.3f `se' ")  F=" %6.1f `F'
        }
    }
}
postclose `P'

* add none (year FE) and all ten (both time FE) from 48s
import delimited using "`T'/im_d5_fs_rf_2sls_rol_controls.csv", clear case(preserve)
gen str4 cs = cond(spec == 1, "none", "all")
gen str2 fe = cond(spec == 3, "uf", "yr")
keep rol cs fe outcome fs fsse iv ivse ivp F ym N
append using `iv'
isid rol cs fe outcome
export delimited using "`T'/im_d5_two_controls_2sls.csv", replace
tempfile ivall
save `ivall'

use `bal', clear
export delimited using "`T'/im_d5_two_controls_balance.csv", replace

/**********************************************************************
* 5. Tables: rows = outcome x control set; columns = ROL x time FE
**********************************************************************/

local l_none "No program-year controls"
local l_two  "Two: applicants \(t-1\), years of accreditation"
local l_all  "All ten"

capture program drop putrow
program define putrow
    * args: handle label byvar cs ; data in memory with rol cs fe k b se p
    args h lab x cs
    file write `h' "\quad `lab'"
    forvalues k = 1/6 {
        quietly summarize b if x == "`x'" & cs == "`cs'" & k == `k'
        local b = r(mean)
        quietly summarize p if x == "`x'" & cs == "`cs'" & k == `k'
        local st = cond(r(mean) < 0.01, "\sym{***}", cond(r(mean) < 0.05, "\sym{**}", cond(r(mean) < 0.10, "\sym{*}", "")))
        file write `h' " & " %6.3f (`b') "`st'"
    }
    file write `h' " \\" _n
    forvalues k = 1/6 {
        quietly summarize se if x == "`x'" & cs == "`cs'" & k == `k'
        file write `h' " & (" %5.3f (r(mean)) ")"
    }
    file write `h' " \\" _n
end

capture program drop head6
program define head6
    args h
    file write `h' "\begin{tabular}{l*{6}{c}}" _n "\toprule" _n
    file write `h' "ROL FE & \multicolumn{2}{c}{Top 1 + univ. (main)} & \multicolumn{2}{c}{First three pref.} & \multicolumn{2}{c}{Program set} \\" _n
    file write `h' "\cmidrule(lr){2-3}\cmidrule(lr){4-5}\cmidrule(lr){6-7}" _n
    file write `h' "Time FE" _dup(3) " & Year & U, F \(\times\) yr" " \\" _n
end

* 2SLS
use `ivall', clear
rename (outcome iv ivse ivp) (x b se p)
gen byte k = 2 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + (fe == "uf") + 1
file open A using "`T'/im_d5_two_controls_2sls.tex", write replace
head6 A
foreach o in program uni he {
    local ol = cond("`o'" == "program", "Graduation, enrolled program", cond("`o'" == "uni", "Graduation, any university", "Graduation, any higher education"))
    file write A "\midrule" _n "\multicolumn{7}{l}{\textit{`ol' (pp per ten entrants)}} \\" _n
    foreach cs in none two all {
        putrow A "`l_`cs''" `o' `cs'
    }
}
file write A "\midrule" _n "Students"
forvalues k = 1/6 {
    quietly summarize N if x == "program" & cs == "two" & k == `k'
    file write A " & " %9.0fc (r(mean))
}
file write A " \\" _n "\bottomrule" _n "\end{tabular}" _n
file close A

* balance
use `bal', clear
gen byte k = 2 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + (fe == "uf") + 1
file open Bt using "`T'/im_d5_two_controls_balance.tex", write replace
head6 Bt
foreach x in yhat nem psu_lm {
    local xl = cond("`x'" == "yhat", "Predicted graduation, all covariates (\%)", cond("`x'" == "nem", "NEM (points)", "PSU (points)"))
    file write Bt "\midrule" _n "\multicolumn{7}{l}{\textit{`xl', per ten seats}} \\" _n
    foreach cs in none two all {
        putrow Bt "`l_`cs''" `x' `cs'
    }
}
file write Bt "\midrule" _n "Students"
forvalues k = 1/6 {
    quietly summarize N if x == "yhat" & cs == "two" & k == `k'
    file write Bt " & " %9.0fc (r(mean))
}
file write Bt " \\" _n "\bottomrule" _n "\end{tabular}" _n
file close Bt

di as result "62_design5_two_controls.do finished."
