/**********************************************************************
* 59b_design5_balance_psu_quantiles.do
*
* 2026-11-24 meeting (Emilio, issue #10): the balance table with PSU
* held fixed (51, im_d5_balance_psu_rolctrl.tex) controlling for PSU
* quantiles instead of the linear score. Companion of 59 (2SLS).
*
*   x_i = g Z_pt/10 + PSU quantile dummies + [c_pt] + FE + phi_ROL(i) + u_i
*
*   x  : private-paid, municipal, private-subsidized school, NEM, BEA,
*        female, applications in the ROL (binary in 0-100); predicted
*        graduation from all but PSU (yhat_np, as 51)
*   PSU control: dummies for quintiles or deciles of PSU language+math
*        within each admission year (missing PSU: own category)
*   samples: each ROL on its own non-singleton sample (as 51)
*   specifications: (a) program + year + ROL FE; (b) (a) + demand in
*        t-1, accreditation and tuition; (c) (b) with university x year
*        and field x year FE (51 s3p-s5p)
*   SE : clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_balance_psu_q5.tex, im_d5_balance_psu_q10.tex (as 51's
*   im_d5_balance_psu_rolctrl.tex), im_d5_balance_psu_quantiles.csv
*   im_d5_psu_flex_c.tex: deck summary, specification (c) only, PSU
*     linear / quintiles / deciles; panel A 2SLS (59); panel B balance
*     index, with PSU in the index (59c) or held fixed; panel C
*     covariates with PSU held fixed
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
*         $psu_raw/A_INSCRITOS_PUNTAJES_PSU_YYYY_PRIV_MRUN.csv (BEA)
*         output/inframarginal/tables/im_d5_balance_rolctrl.csv (51)
*         output/inframarginal/tables/im_d5_psu_quantiles.csv (59; run 59 first)
*         output/inframarginal/tables/im_d5_balance_index_psuq.csv (59c; run 59c first)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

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
* 2. Sample, outcomes and controls (as 51)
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

* PSU quantiles within year; missing PSU -> own category (0)
foreach q in 5 10 {
    gen byte psu_q`q' = 0
    forvalues y = 2007/2016 {
        quietly xtile tmp = psu_lm if ao_proceso == `y', nq(`q')
        quietly replace psu_q`q' = tmp if ao_proceso == `y' & !missing(tmp)
        drop tmp
    }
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
* 3. Estimation
**********************************************************************/

local xs "priv mun subv nem bea female n_apps yhat_np"
foreach r in top1u top3 set {
    quietly reghdfe yhat Z10, absorb(programs ao_proceso rol_`r')
    gen byte s_`r' = e(sample)
}

tempname P
tempfile res
postfile `P' str6 rol byte spec str4 psu str8 x double(b se p mean) long N using `res', replace
foreach r in top1u top3 set {
    forvalues s = 1/3 {
        local fe "`fe`s'' rol_`r'"
        foreach q in 5 10 {
            foreach x of local xs {
                quietly reghdfe `x' Z10 i.psu_q`q' `cp`s'' if s_`r', absorb(`fe') vce(cluster pt)
                local b  = _b[Z10]
                local se = _se[Z10]
                local df = e(df_r)
                local N  = e(N)
                quietly summarize `x' if s_`r'
                post `P' ("`r'") (`s') ("q`q'") ("`x'") (`b') (`se') ///
                    (2 * ttail(`df', abs(`b' / `se'))) (r(mean)) (`N')
            }
            di as result "`r' s`s' q`q' done"
        }
    }
}
postclose `P'

use `res', clear
gen byte k = 3 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec
export delimited using "$im_out/tables/im_d5_balance_psu_quantiles.csv", replace

/**********************************************************************
* 4. Tables (layout of 51's im_d5_balance_psu_rolctrl.tex)
**********************************************************************/

local lab_priv    "Private-paid school (\%)"
local lab_mun     "Municipal school (\%)"
local lab_subv    "Private-subsidized school (\%)"
local lab_nem     "NEM (points)"
local lab_bea     "BEA, top 10\% of own school (\%)"
local lab_female  "Female (\%)"
local lab_n_apps  "Applications in the ROL (number)"
local lab_yhat_np "Predicted grad., all but PSU, PSU fixed (\%)"

capture program drop putcell
program define putcell
    args h q k x
    quietly summarize se if psu == "`q'" & k == `k' & x == "`x'"
    if r(N) == 0 | r(mean) == 0 | missing(r(mean)) {
        file write `h' " & --"
        exit
    }
    quietly summarize p if psu == "`q'" & k == `k' & x == "`x'"
    local st = cond(r(mean) < 0.01, "\sym{***}", cond(r(mean) < 0.05, "\sym{**}", cond(r(mean) < 0.10, "\sym{*}", "")))
    quietly summarize b if psu == "`q'" & k == `k' & x == "`x'"
    file write `h' " & " %6.3f (r(mean)) "`st'"
end
capture program drop putse
program define putse
    args h q k x
    quietly summarize se if psu == "`q'" & k == `k' & x == "`x'"
    if r(N) == 0 | r(mean) == 0 | missing(r(mean)) {
        file write `h' " & "
        exit
    }
    file write `h' " & (" %5.3f (r(mean)) ")"
end

foreach q in q5 q10 {
    local qlab = cond("`q'" == "q5", "Quintiles", "Deciles")
    file open T using "$im_out/tables/im_d5_balance_psu_`q'.tex", write replace
    file write T "\begin{tabular}{lc*{9}{c}}" _n "\toprule" _n
    file write T "ROL FE & & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
    file write T "\cmidrule(lr){3-5}\cmidrule(lr){6-8}\cmidrule(lr){9-11}" _n " & Mean"
    forvalues k = 1/9 {
        file write T " & (`k')"
    }
    file write T " \\" _n
    file write T "PSU control & " _dup(9) " & `qlab'" " \\" _n
    file write T "Program-year controls & " _dup(3) " & -- & Yes & Yes" " \\" _n
    file write T "Time FE & " _dup(3) " & Year & Year & U, F \(\times\) yr" " \\" _n "\midrule" _n
    foreach x of local xs {
        if "`x'" == "priv"    file write T "\multicolumn{11}{l}{\textit{Panel A. Socioeconomic proxies}} \\" _n
        if "`x'" == "nem"     file write T "\addlinespace" _n "\multicolumn{11}{l}{\textit{Panel B. Achievement and other predetermined}} \\" _n
        if "`x'" == "yhat_np" file write T "\addlinespace" _n "\multicolumn{11}{l}{\textit{Joint tests}} \\" _n
        quietly summarize mean if rol == "top1u" & spec == 1 & psu == "`q'" & x == "`x'"
        file write T "`lab_`x''" " & " %6.2f (r(mean))
        forvalues k = 1/9 {
            putcell T `q' `k' `x'
        }
        file write T " \\" _n " & "
        forvalues k = 1/9 {
            putse T `q' `k' `x'
        }
        file write T " \\" _n
    }
    file write T "\midrule" _n "Students & "
    forvalues k = 1/9 {
        quietly summarize N if psu == "`q'" & k == `k' & x == "yhat_np"
        file write T " & " %9.0fc (r(mean))
    }
    file write T " \\" _n "\bottomrule" _n "\end{tabular}" _n
    file close T
}

/**********************************************************************
* 5. Deck summary: specification (c), PSU linear / quintiles / deciles
*    Panel A 2SLS (59; linear rows from 48t), panel B balance (above;
*    linear from 51: covariates s5p, index s5)
**********************************************************************/

preserve
    import delimited using "$im_out/tables/im_d5_balance_rolctrl.csv", clear case(preserve)
    keep if inlist(rol, "top1u", "top3", "set")
    keep if (spec == "s5p" & x != "yhat_np") | (spec == "s5" & x == "yhat_np")
    keep if inlist(x, "priv", "mun", "subv", "nem", "bea", "female", "n_apps", "yhat_np")
    gen str4 psu = "lin"
    keep rol psu x b se p
    tempfile blin
    save `blin'
    import delimited using "$im_out/tables/im_d5_psu_quantiles.csv", clear case(preserve)
    keep if spec == 3
    rename outcome x
    keep rol psu x b se p
    tempfile iv
    save `iv'
    * index built with PSU linear / quintiles / deciles, no PSU control (59c)
    import delimited using "$im_out/tables/im_d5_balance_index_psuq.csv", clear case(preserve)
    keep if spec == 3
    gen str8 x = "idx_psu"
    keep rol psu x b se p
    tempfile idx
    save `idx'
restore
preserve
    keep if spec == 3
    keep rol psu x b se p
    append using `blin'
    append using `iv'
    append using `idx'
    gen byte c = 3 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + ///
        cond(psu == "lin", 1, cond(psu == "q5", 2, 3))
    capture program drop putc
    program define putc
        args h x c
        quietly summarize se if x == "`x'" & c == `c'
        if r(N) == 0 | r(mean) == 0 | missing(r(mean)) {
            file write `h' " & --"
            exit
        }
        quietly summarize p if x == "`x'" & c == `c'
        local st = cond(r(mean) < 0.01, "\sym{***}", cond(r(mean) < 0.05, "\sym{**}", cond(r(mean) < 0.10, "\sym{*}", "")))
        quietly summarize b if x == "`x'" & c == `c'
        file write `h' " & " %6.3f (r(mean)) "`st'"
    end
    capture program drop putcse
    program define putcse
        args h x c
        quietly summarize se if x == "`x'" & c == `c'
        if r(N) == 0 | r(mean) == 0 | missing(r(mean)) {
            file write `h' " & "
            exit
        }
        file write `h' " & (" %5.3f (r(mean)) ")"
    end
    local lab_iv_program "Graduation, enrolled program"
    local lab_iv_uni     "Graduation, any university"
    local lab_iv_he      "Graduation, any higher education"
    local lab_idx_psu    "PSU in the index"
    local lab_yhat_np    "PSU held fixed (index without PSU)"
    file open T using "$im_out/tables/im_d5_psu_flex_c.tex", write replace
    file write T "\begin{tabular}{l*{9}{c}}" _n "\toprule" _n
    file write T "ROL FE & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
    file write T "\cmidrule(lr){2-4}\cmidrule(lr){5-7}\cmidrule(lr){8-10}" _n
    file write T "PSU control" _dup(3) " & Linear & Quint. & Dec." " \\" _n "\midrule" _n
    file write T "\multicolumn{10}{l}{\textit{Panel A. 2SLS, pp per ten entrants}} \\" _n
    foreach x in iv_program iv_uni iv_he idx_psu yhat_np priv mun subv nem bea female n_apps {
        if "`x'" == "idx_psu" file write T "\addlinespace" _n "\multicolumn{10}{l}{\textit{Panel B. Balance index: predicted graduation (\%), per ten seats}} \\" _n
        if "`x'" == "priv" file write T "\addlinespace" _n "\multicolumn{10}{l}{\textit{Panel C. Covariates with PSU held fixed, per ten seats}} \\" _n
        file write T "`lab_`x''"
        forvalues c = 1/9 {
            putc T `x' `c'
        }
        file write T " \\" _n
        forvalues c = 1/9 {
            putcse T `x' `c'
        }
        file write T " \\" _n
    }
    file write T "\bottomrule" _n "\end{tabular}" _n
    file close T
restore

list rol spec psu x b se if inlist(x, "nem", "yhat_np"), sepby(rol) noobs abbreviate(8)
di as result "59b_design5_balance_psu_quantiles.do finished."
