/**********************************************************************
* 60b_design5_heterogeneity_selectivity_terciles.do
*
* Design V (issue #10): 2SLS heterogeneity by program selectivity with
* program-level, predetermined measures (60 used the mean PSU of the
* Design V students over 2007-2016, which moves with the seats and only
* describes inframarginals). Two measures, terciles across programs:
*
*   adm : mean PSU (language-math, best of current and previous year,
*         as 02_build/16) of every admitted applicant (estado 24) of the
*         program, mean of the yearly means over 2007-2009
*   cut : admission cutoff (min application score among admitted,
*         02_build/01), mean over 2007-2009; in each program's weighted
*         score, so less comparable across programs (robustness)
*   Programs not observed in 2007-2009 (e.g. universities that joined
*   SUA in 2012): their first three years. Terciles across the programs
*   of the analysis sample (each program counts once).
*
*   Y_i = b n_pt + x_i'b2 + c_pt'a + phi_p + [phi_t | phi_u(p)t +
*         phi_f(p)t] + phi_ROL(i) + e_i,  n_pt instrumented by Z_pt,
*         estimated separately in each tercile (as 60)
*   difference: T3 - T1, SE sqrt(se_3^2 + se_1^2) (disjoint programs)
*   ROL FE: main, first three preferences, program set; specs (b), (c)
*   Y    : graduation within 8 years, enrolled program / any university;
*          pp per ten entrants
*   SE   : clustered by program-year; KP F
*
* Outputs (output/inframarginal/tables/):
*   im_d5_het_sel_terciles.tex / .csv
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
*         $processed/program_year_controls_2007_2016.dta (02_build/20)
*         $processed/applications.dta, psu_scores.dta (01_clean)
*         $processed/cutoffs.dta (02_build/01)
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
* 1. Program-level selectivity
**********************************************************************/

* (i) mean PSU of admitted applicants, by program-year
use mrun ao_proceso lyc_actual mate_actual lyc_anterior mate_anterior ///
    using "$processed/psu_scores.dta", clear
gen double psu_lm = max((lyc_actual + mate_actual) / 2, ///
                        (lyc_anterior + mate_anterior) / 2)
replace psu_lm = . if psu_lm == 0
keep mrun ao_proceso psu_lm
duplicates drop mrun ao_proceso, force
tempfile psu
save `psu'

use mrun ao_proceso codigo_carrera estado_preferencia ///
    using "$processed/applications.dta", clear
keep if estado_preferencia == $admitted & inrange(ao_proceso, 2007, 2016)
merge m:1 mrun ao_proceso using `psu', keep(master match) nogen
harmonize_code codigo_carrera codigo_carrera_harmonized
collapse (mean) adm_y = psu_lm (count) n_adm = psu_lm, ///
    by(codigo_carrera_harmonized ao_proceso)
tempfile adm
save `adm'

* (ii) cutoffs, by program-year
use "$processed/cutoffs.dta", clear
harmonize_code codigo_carrera codigo_carrera_harmonized
collapse (min) cut_y = cutoff_regular, by(codigo_carrera_harmonized ao_proceso)
merge 1:1 codigo_carrera_harmonized ao_proceso using `adm', nogen

* program level: 2007-2009, else the first three years observed
foreach m in adm cut {
    bysort codigo_carrera_harmonized (ao_proceso): gen int r_`m' = sum(!missing(`m'_y))
    by codigo_carrera_harmonized: egen double `m'_pre = mean(cond(inrange(ao_proceso, 2007, 2009), `m'_y, .))
    by codigo_carrera_harmonized: egen double `m'_f3  = mean(cond(r_`m' <= 3 & !missing(`m'_y), `m'_y, .))
    gen double `m'_p = cond(!missing(`m'_pre), `m'_pre, `m'_f3)
    gen byte `m'_from_f3 = missing(`m'_pre) & !missing(`m'_f3)
}
bysort codigo_carrera_harmonized: keep if _n == 1
keep codigo_carrera_harmonized adm_p cut_p adm_from_f3 cut_from_f3
correlate adm_p cut_p
tempfile selp
save `selp'

/**********************************************************************
* 2. Sample (as 60), terciles
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
merge m:1 codigo_carrera_harmonized ao_proceso ///
    using "$processed/program_year_controls_2007_2016.dta", ///
    keep(master match) gen(_m_ctrl)
merge m:1 codigo_carrera_harmonized using `selp', keep(master match) gen(_m_sel)
tab _m_sel

egen long pt         = group(program_id_rank_analysis ao_proceso)
egen long programs   = group(program_id_rank_analysis)
egen long uni_year   = group(sigla_universidad ao_proceso)
egen long field_year = group(field ao_proceso)
foreach v in program uni {
    local src = cond("`v'" == "program", "graduates_enrolled_program_8y", "graduates_`v'_8y")
    gen double y_`v' = 100 * `src'
}

* terciles across the programs of the sample
egen byte tagp = tag(programs)
foreach m in adm cut {
    quietly xtile tmp = `m'_p if tagp, nq(3)
    bysort programs: egen byte g_`m' = max(tmp)
    drop tmp
    tabstat `m'_p if tagp, by(g_`m') stat(n min mean max)
    tab g_`m'
}
tab adm_from_f3 if tagp
tab g_adm g_cut if tagp

* program-level description by tercile (for the table)
tempname D
tempfile desc
postfile `D' str3 g byte v double(m_adm m_cut m_size) long(nprog) using `desc', replace
bysort programs: egen double size_p = mean(N_total_enter)
foreach m in adm cut {
    forvalues v = 1/3 {
        quietly summarize adm_p if tagp & g_`m' == `v'
        local a = r(mean)
        local np = r(N)
        quietly summarize cut_p if tagp & g_`m' == `v'
        local c = r(mean)
        quietly summarize size_p if tagp & g_`m' == `v'
        post `D' ("`m'") (`v') (`a') (`c') (r(mean)) (`np')
    }
}
postclose `D'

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
local fe2 "programs ao_proceso"
local fe3 "programs uni_year field_year"

/**********************************************************************
* 3. Estimation
**********************************************************************/

tempname P
tempfile res
postfile `P' str6 rol byte spec str3 g byte v str8 outcome ///
    double(fs fsse iv ivse F ym) long(N npt) using `res', replace
foreach r in top1u top3 set {
    forvalues s = 2/3 {
        local fe "`fe`s'' rol_`r'"
        foreach g in adm cut {
            forvalues v = 1/3 {
                local cond "g_`g' == `v'"
                quietly reghdfe N_total_enter Z_total_cupos `ctrl' `cpt' if `cond', ///
                    absorb(`fe') vce(cluster pt)
                local fs   = _b[Z_total_cupos]
                local fsse = _se[Z_total_cupos]
                foreach y in program uni {
                    quietly ivreghdfe y_`y' (N_total_enter = Z_total_cupos) `ctrl' `cpt' ///
                        if `cond', absorb(`fe') cluster(pt)
                    local iv   = 10 * _b[N_total_enter]
                    local ivse = 10 * _se[N_total_enter]
                    local F    = e(widstat)
                    local N    = e(N)
                    tempvar es
                    gen byte `es' = e(sample)
                    quietly summarize y_`y' if `es'
                    local ym = r(mean)
                    egen byte np_tg = tag(pt) if `es'
                    quietly count if np_tg == 1
                    local npt = r(N)
                    drop np_tg `es'
                    post `P' ("`r'") (`s') ("`g'") (`v') ("`y'") (`fs') (`fsse') ///
                        (`iv') (`ivse') (`F') (`ym') (`N') (`npt')
                    di as result "`r' s`s' `g'=`v' `y': FS " %6.3f `fs' "  2SLS " %7.3f `iv' ///
                        " (" %6.3f `ivse' ")  F=" %6.1f `F' "  N=" `N'
                }
            }
        }
    }
}
postclose `P'

use `res', clear
gen double ivp = 2 * normal(-abs(iv / ivse))
preserve
    keep if inlist(v, 1, 3)
    keep rol spec g v outcome iv ivse
    reshape wide iv ivse, i(rol spec g outcome) j(v)
    gen double d   = iv3 - iv1
    gen double dse = sqrt(ivse3^2 + ivse1^2)
    gen double dp  = 2 * normal(-abs(d / dse))
    keep rol spec g outcome d dse dp
    tempfile dif
    save `dif'
restore
merge m:1 rol spec g outcome using `dif', nogen
merge m:1 g v using `desc', nogen
sort g outcome rol spec v
export delimited using "$im_out/tables/im_d5_het_sel_terciles.csv", replace
list rol spec g v outcome iv ivse F N d dp, sepby(g outcome) noobs abbreviate(8)

/**********************************************************************
* 4. Table: rows = measure x outcome x tercile; columns = ROL x spec
**********************************************************************/

gen byte k = 2 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec - 1

capture program drop cell
program define cell
    args var g v o k
    quietly summarize `var' if g == "`g'" & v == `v' & outcome == "`o'" & k == `k'
    c_local val = r(mean)
end

local lv1 "Tercile 1 (least selective)"
local lv2 "Tercile 2"
local lv3 "Tercile 3 (most selective)"
local lo_program "Graduation, enrolled program"
local lo_uni     "Graduation, any university"

file open T using "$im_out/tables/im_d5_het_sel_terciles.tex", write replace
file write T "\begin{tabular}{l*{6}{c}}" _n "\toprule" _n
file write T "ROL FE & \multicolumn{2}{c}{Top 1 + univ. (main)} & \multicolumn{2}{c}{First three pref.} & \multicolumn{2}{c}{Program set} \\" _n
file write T "\cmidrule(lr){2-3}\cmidrule(lr){4-5}\cmidrule(lr){6-7}" _n
file write T "Individual controls" _dup(6) " & Yes" " \\" _n
file write T "Program-year controls \(c_{pt}\)" _dup(6) " & Yes" " \\" _n
file write T "Program FE" _dup(6) " & Yes" " \\" _n
file write T "Time FE" _dup(3) " & Year & U, F \(\times\) yr" " \\" _n
foreach g in adm cut {
    local gl = cond("`g'" == "adm", "Panel A. Terciles of the program's mean PSU of admitted applicants (measured in 2007--2009; cohorts 2007--2016)", "Panel B. Terciles of the program's admission cutoff (measured in 2007--2009; cohorts 2007--2016)")
    file write T "\midrule" _n "\multicolumn{7}{l}{\textbf{`gl'}} \\" _n
    foreach o in program uni {
        file write T "\multicolumn{7}{l}{\textit{`lo_`o''}} \\" _n
        forvalues v = 1/3 {
            file write T "\quad `lv`v''"
            forvalues k = 1/6 {
                cell iv `g' `v' `o' `k'
                local b = `val'
                cell ivp `g' `v' `o' `k'
                stars `val' st
                file write T " & " %6.3f (`b') "`st'"
            }
            file write T " \\" _n
            forvalues k = 1/6 {
                cell ivse `g' `v' `o' `k'
                file write T " & (" %5.3f (`val') ")"
            }
            file write T " \\" _n
        }
        file write T "\quad Difference T3 \(-\) T1"
        forvalues k = 1/6 {
            cell d `g' 3 `o' `k'
            local b = `val'
            cell dp `g' 3 `o' `k'
            stars `val' st
            file write T " & " %6.3f (`b') "`st'"
        }
        file write T " \\" _n
        forvalues k = 1/6 {
            cell dse `g' 3 `o' `k'
            file write T " & (" %5.3f (`val') ")"
        }
        file write T " \\" _n
    }
    file write T "\multicolumn{7}{l}{\textit{First stage, entrants per seat [KP F]}} \\" _n
    forvalues v = 1/3 {
        file write T "\quad `lv`v''"
        forvalues k = 1/6 {
            cell fs `g' `v' program `k'
            local b = `val'
            cell F `g' `v' program `k'
            file write T " & " %5.3f (`b') " [" %3.0f (`val') "]"
        }
        file write T " \\" _n
    }
    file write T "\multicolumn{7}{l}{\textit{Students}} \\" _n
    forvalues v = 1/3 {
        file write T "\quad `lv`v''"
        forvalues k = 1/6 {
            cell N `g' `v' program `k'
            file write T " & " %9.0fc (`val')
        }
        file write T " \\" _n
    }
    file write T "\multicolumn{7}{l}{\textit{Programs: mean admitted PSU / mean cutoff / mean entrants / number}} \\" _n
    forvalues v = 1/3 {
        cell m_adm `g' `v' program 1
        local a = `val'
        cell m_cut `g' `v' program 1
        local c = `val'
        cell m_size `g' `v' program 1
        local z = `val'
        cell nprog `g' `v' program 1
        file write T "\quad `lv`v'' & \multicolumn{6}{c}{" %5.0f (`a') " / " %5.0f (`c') " / " %4.0f (`z') " / " %4.0f (`val') "} \\" _n
    }
}
file write T "\bottomrule" _n "\end{tabular}" _n
file close T

di as result "60b_design5_heterogeneity_selectivity_terciles.do finished."
