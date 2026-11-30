/**********************************************************************
* 60_design5_heterogeneity_size_selectivity.do
*
* 2026-11-24 meeting (issue #10): does the Design V 2SLS differ between
* small and large programs? Split-sample 2SLS of 48s/48t (results slide,
* specifications (b) and (c)) under the main, first-three and
* program-set ROL FE. Selectivity: 60b (program-level, predetermined
* terciles). A median split by the mean PSU of the Design V students in
* 2007-2016 was tried here first and dropped: that measure moves with
* the seats and describes only inframarginals.
*
*   Y_i = b n_pt + x_i'b2 + c_pt'a + phi_p + [phi_t | phi_u(p)t +
*         phi_f(p)t] + phi_ROL(i) + e_i,  n_pt instrumented by Z_pt,
*         estimated separately in each group
*   groups (program level, over the 2007-last cohort sample):
*     size       : mean entrants N_pt of the program (student-weighted,
*                  as 57), above / below the median program (~52)
*   difference: b_1 - b_0 with SE sqrt(se_1^2 + se_0^2); the groups are
*     sets of programs, so the program-year clusters do not overlap
*   x    : PSU, NEM, female, private-paid, municipal, missing indicators
*   c_pt : demand in t-1 (4) and accreditation and tuition (6), missing
*          -> 0 plus indicator
*   Y    : graduation within 8 years, enrolled program / any university
*          / any higher-education institution; pp per ten entrants
*   SE   : clustered by program-year; KP F
*
* Outputs (output/inframarginal/tables/):
*   im_d5_het_size_sel.tex   2SLS by group, both specifications
*   im_d5_het_size_sel.csv   every estimate (FS, 2SLS, F, N, mean)
*
* Inputs: $processed/design5_individual_2007_2016.dta (02_build/16)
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
* 1. Sample (as 48s/48t), groups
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
foreach v in program uni he {
    local src = cond("`v'" == "program", "graduates_enrolled_program_8y", "graduates_`v'_8y")
    gen double y_`v' = 100 * `src'
}

* groups (before PSU missing -> 0)
bysort programs: egen double size_p = mean(N_total_enter)
egen byte tagp = tag(programs)
quietly summarize size_p if tagp, detail
local med_size = r(p50)
gen byte g_big = size_p > `med_size' if !missing(size_p)
di as result "median program: size " %6.1f `med_size' " entrants"
tab g_big if tagp
tab g_big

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
* 2. Estimation
**********************************************************************/

tempname P
tempfile res
postfile `P' str6 rol byte spec str3 g byte v str8 outcome ///
    double(fs fsse iv ivse F ym) long(N npt nprog) using `res', replace
foreach r in top1u top3 set {
    forvalues s = 2/3 {
        local fe "`fe`s'' rol_`r'"
        foreach g in big {
            forvalues v = 0/1 {
                local cond "g_`g' == `v'"
                quietly reghdfe N_total_enter Z_total_cupos `ctrl' `cpt' if `cond', ///
                    absorb(`fe') vce(cluster pt)
                local fs   = _b[Z_total_cupos]
                local fsse = _se[Z_total_cupos]
                foreach y in program uni he {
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
                    quietly distinct pt if `es'
                    local npt = r(ndistinct)
                    quietly distinct programs if `es'
                    local nprog = r(ndistinct)
                    drop `es'
                    post `P' ("`r'") (`s') ("`g'") (`v') ("`y'") (`fs') (`fsse') ///
                        (`iv') (`ivse') (`F') (`ym') (`N') (`npt') (`nprog')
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
* difference large - small
preserve
    keep rol spec g v outcome iv ivse
    reshape wide iv ivse, i(rol spec g outcome) j(v)
    gen double d    = iv1 - iv0
    gen double dse  = sqrt(ivse1^2 + ivse0^2)
    gen double dp   = 2 * normal(-abs(d / dse))
    keep rol spec g outcome d dse dp
    tempfile dif
    save `dif'
restore
merge m:1 rol spec g outcome using `dif', nogen
sort g outcome rol spec v
export delimited using "$im_out/tables/im_d5_het_size_sel.csv", replace
list rol spec g v outcome iv ivse F N d dp, sepby(g outcome) noobs abbreviate(8)

/**********************************************************************
* 3. Table: rows = group x outcome; columns = ROL x spec (b), (c)
**********************************************************************/

gen byte k = 2 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec - 1

capture program drop cell
program define cell
    args var g v o k
    quietly summarize `var' if g == "`g'" & v == `v' & outcome == "`o'" & k == `k'
    c_local val = r(mean)
end

local lbig0 "Small (below median)"
local lbig1 "Large (above median)"
local lo_program "Graduation, enrolled program"
local lo_uni     "Graduation, any university"
local lo_he      "Graduation, any higher education"

file open T using "$im_out/tables/im_d5_het_size_sel.tex", write replace
file write T "\begin{tabular}{l*{6}{c}}" _n "\toprule" _n
file write T "ROL FE & \multicolumn{2}{c}{Top 1 + univ. (main)} & \multicolumn{2}{c}{First three pref.} & \multicolumn{2}{c}{Program set} \\" _n
file write T "\cmidrule(lr){2-3}\cmidrule(lr){4-5}\cmidrule(lr){6-7}" _n
file write T "Individual controls" _dup(6) " & Yes" " \\" _n
file write T "Program-year controls \(c_{pt}\)" _dup(6) " & Yes" " \\" _n
file write T "Program FE" _dup(6) " & Yes" " \\" _n
file write T "Time FE" _dup(3) " & Year & U, F \(\times\) yr" " \\" _n
foreach g in big {
    local gl "Program size (mean entrants)"
    file write T "\midrule" _n "\multicolumn{7}{l}{\textbf{`gl'}} \\" _n
    foreach o in program uni he {
        file write T "\multicolumn{7}{l}{\textit{`lo_`o''}} \\" _n
        forvalues v = 0/1 {
            file write T "\quad `l`g'`v''"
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
        file write T "\quad Difference"
        forvalues k = 1/6 {
            cell d `g' 1 `o' `k'
            local b = `val'
            cell dp `g' 1 `o' `k'
            stars `val' st
            file write T " & " %6.3f (`b') "`st'"
        }
        file write T " \\" _n
        forvalues k = 1/6 {
            cell dse `g' 1 `o' `k'
            file write T " & (" %5.3f (`val') ")"
        }
        file write T " \\" _n
    }
    forvalues v = 0/1 {
        file write T "\quad First stage [KP F], `=lower("`l`g'`v''")'"
        forvalues k = 1/6 {
            cell fs `g' `v' program `k'
            local b = `val'
            cell F `g' `v' program `k'
            file write T " & " %5.3f (`b') " [" %3.0f (`val') "]"
        }
        file write T " \\" _n
    }
    forvalues v = 0/1 {
        file write T "\quad Students, `=lower("`l`g'`v''")'"
        forvalues k = 1/6 {
            cell N `g' `v' program `k'
            file write T " & " %9.0fc (`val')
        }
        file write T " \\" _n
    }
}
file write T "\bottomrule" _n "\end{tabular}" _n
file close T

di as result "60_design5_heterogeneity_size_selectivity.do finished."
