/**********************************************************************
* 61_design5_tm1_field_duration.do
*
* Design V (issue #10): the positive coefficient on seats in t-1 (the
* year before entry) in the graduation distributed lag sits in large
* and in more selective programs (57, T5). Where within them? Split the
* distributed lag by broad field and by formal duration, within large
* programs, within more selective programs and in all programs.
*
*   distributed lag (as 52 and 57):
*      y_i = sum_{k=-3..3} g_k Z_p,t+k/10 + x_i'd + c_pt'a + phi_p
*            + [phi_t | phi_u(p)t + phi_f(p)t] + phi_ROL(i) + e_i
*      y = graduation within 8 years, enrolled program (pp); cohorts
*      2010-last cohort (leads and lags observed)
*   groups (program level, over the distributed-lag sample, as 57):
*      large    : mean entrants above the median program
*      selective: mean entrant PSU above the median program
*   splits within each group:
*      field    : the ten broad fields of 02_build (field)
*      duration : formal duration of the program (median over its
*                 years, semesters): up to 9 / 10 / 11 or more
*   ROL FE: main (1st preference + set of universities), first three
*      preferences, set of programs; specifications (b) and (c)
*   SE: clustered by program-year
*
* Outputs (output/inframarginal/tables/):
*   im_d5_tm1_field_duration.csv   every coefficient (grp, split, cell,
*                                  rol, spec, k, b, se, p, N, programs)
*   im_d5_tm1_field_duration_<rol>_<spec>.tex  coefficient on seats in
*                  t-1 and in t; rol = top1u, top3, set; spec = b, c
*
* Inputs: as 52 and 57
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
* 1. Instrument leads and lags (as 52 and 57)
**********************************************************************/

capture program drop harmonize_code
program define harmonize_code
    args in out
    tempvar s
    gen `s' = strtrim(string(`in', "%12.0f"))
    gen long `out' = `in'
    replace `out' = real(substr(`s', 1, length(`s')-2) + "0" + ///
        substr(`s', length(`s')-1, 2)) if length(`s') == 4
end

tempfile zx
forvalues y = 2007/2019 {
    import excel using "$demre_raw/Postulacion/OfertaAcadémica_Admisión`y'.xlsx", ///
        firstrow clear allstring
    rename *, upper
    capture rename CODIGO_CARRERA CODIGO
    keep CODIGO TOTAL_CUPOS
    destring CODIGO TOTAL_CUPOS, replace force
    drop if missing(CODIGO)
    gen int ao_proceso = `y'
    if `y' > 2007 append using `zx'
    save `zx', replace
}
harmonize_code CODIGO codigo_carrera_harmonized
collapse (max) zx = TOTAL_CUPOS, by(codigo_carrera_harmonized ao_proceso)
replace zx = . if zx <= 0
xtset codigo_carrera_harmonized ao_proceso
foreach k in 1 2 3 {
    gen double Zm`k' = L`k'.zx / 10
    gen double Zp`k' = F`k'.zx / 10
}
keep codigo_carrera_harmonized ao_proceso Zm? Zp?
tempfile zll
save `zll'

/**********************************************************************
* 2. Sample (as 57), controls, groups and splits
**********************************************************************/

use "$processed/design5_individual_2007_2016.dta", clear
keep if _m_panel == 3 & ao_proceso <= `last_cohort'
keep if pick_toppref & ao_proceso == first_year_i
duplicates drop mrun, force
merge m:1 codigo_carrera_harmonized ao_proceso using `zll', keep(master match) nogen
merge m:1 codigo_carrera_harmonized ao_proceso ///
    using "$processed/program_year_controls_2007_2016.dta", ///
    keep(master match) gen(_m_ctrl)

egen long pt         = group(program_id_rank_analysis ao_proceso)
egen long programs   = group(program_id_rank_analysis)
egen long uni_year   = group(sigla_universidad ao_proceso)
egen long field_year = group(field ao_proceso)
gen double y_program = 100 * graduates_enrolled_program_8y
gen double Z10 = Z_total_cupos / 10

* program duration before missing -> 0
bysort programs: egen double dur_p = median(m_duration)

local ctrl ""
foreach v in psu_lm nem female priv mun {
    gen double c_`v' = cond(missing(`v'), 0, `v')
    gen byte   m_`v' = missing(`v')
    local ctrl "`ctrl' c_`v' m_`v'"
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
local terms "Zm3 Zm2 Zm1 Z10 Zp1 Zp2 Zp3"
gen byte dl = !missing(Zm3, Zm2, Zm1, Z10, Zp1, Zp2, Zp3)

* groups (as 57 T5)
bysort programs: egen double size_p = mean(N_total_enter) if dl
bysort programs: egen double sel_p  = mean(psu_lm) if dl
preserve
    keep if dl
    bysort programs: keep if _n == 1
    quietly summarize size_p, detail
    local med_size = r(p50)
    quietly summarize sel_p, detail
    local med_sel = r(p50)
restore
gen byte in_all = dl
gen byte in_big = dl & size_p > `med_size' & !missing(size_p)
gen byte in_sel = dl & sel_p  > `med_sel'  & !missing(sel_p)

* splits
encode field, gen(fld)
quietly levelsof fld, local(fields)
gen byte dur3 = cond(dur_p <= 9, 1, cond(dur_p == 10, 2, 3)) if !missing(dur_p)
label define dur3 1 "Up to 9 semesters" 2 "10 semesters" 3 "11 or more semesters"
label values dur3 dur3
foreach g in all big sel {
    di as result "== `g'"
    tab fld if in_`g'
    tab dur3 if in_`g'
}

/**********************************************************************
* 3. Estimation
**********************************************************************/

tempname P
tempfile res
postfile `P' str3 grp str3 split byte cell str24 lab str6 rol byte spec int k ///
    double(b se p) long(N nprog) using `res', replace

capture program drop postdl
program define postdl
    args P grp split cell lab rol spec nprog
    local k = -3
    foreach v in Zm3 Zm2 Zm1 Z10 Zp1 Zp2 Zp3 {
        post `P' ("`grp'") ("`split'") (`cell') ("`lab'") ("`rol'") (`spec') (`k') ///
            (_b[`v']) (_se[`v']) (2 * ttail(e(df_r), abs(_b[`v'] / _se[`v']))) ///
            (e(N)) (`nprog')
        local ++k
    }
    di as result "`grp' `split' `lab' `rol' s`spec': t-1 " %7.3f _b[Zm1] " (" %6.3f _se[Zm1] ///
        ")  t " %7.3f _b[Z10] " (" %6.3f _se[Z10] ")  N=" e(N) "  programs=" `nprog'
end

foreach r in top1u top3 set {
    forvalues s = 2/3 {
        local fe "`fe`s'' rol_`r'"
        foreach g in all big sel {
            * reference: whole group
            quietly reghdfe y_program `terms' `ctrl' `cpt' if in_`g', absorb(`fe') vce(cluster pt)
            tempvar es
            gen byte `es' = e(sample)
            egen byte np_tg = tag(programs) if `es'
            quietly count if np_tg == 1
            local np = r(N)
            drop np_tg
            drop `es'
            postdl `P' `g' tot 0 "All" `r' `s' `np'
            * by field
            foreach f of local fields {
                local lab : label (fld) `f'
                capture reghdfe y_program `terms' `ctrl' `cpt' if in_`g' & fld == `f', ///
                    absorb(`fe') vce(cluster pt)
                if _rc {
                    di as error "`g' field `lab' `r' s`s': rc " _rc
                    continue
                }
                tempvar es
                gen byte `es' = e(sample)
                egen byte np_tg = tag(programs) if `es'
                quietly count if np_tg == 1
                local np = r(N)
                drop np_tg
                drop `es'
                postdl `P' `g' fld `f' "`lab'" `r' `s' `np'
            }
            * by duration
            forvalues d = 1/3 {
                local lab : label dur3 `d'
                capture reghdfe y_program `terms' `ctrl' `cpt' if in_`g' & dur3 == `d', ///
                    absorb(`fe') vce(cluster pt)
                if _rc {
                    di as error "`g' duration `d' `r' s`s': rc " _rc
                    continue
                }
                tempvar es
                gen byte `es' = e(sample)
                egen byte np_tg = tag(programs) if `es'
                quietly count if np_tg == 1
                local np = r(N)
                drop np_tg
                drop `es'
                postdl `P' `g' dur `d' "`lab'" `r' `s' `np'
            }
        }
    }
}
postclose `P'

use `res', clear
export delimited using "$im_out/tables/im_d5_tm1_field_duration.csv", replace
list grp split lab rol spec b se p N nprog if k == -1, sepby(grp split) noobs abbreviate(10)

/**********************************************************************
* 4. Tables: seats in t-1 and in t, one per ROL FE and specification;
*    rows = split cells, columns = all / large / selective; cells with
*    fewer than 20 programs not shown (--). Field splits: read spec. (b)
*    (with university x year FE a single field leaves few programs per
*    university-year)
**********************************************************************/

keep if inlist(k, -1, 0)
tempfile tb
save `tb'

capture program drop cellv
program define cellv
    args var g sp c k
    quietly summarize `var' if grp == "`g'" & split == "`sp'" & cell == `c' & k == `k'
    c_local val = r(mean)
    c_local n = r(N)
end

foreach r in top1u top3 set {
forvalues s = 2/3 {
use `tb', clear
keep if rol == "`r'" & spec == `s'
replace b = . if nprog < 20
local sl = cond(`s' == 2, "b", "c")
local tfe = cond(`s' == 2, "Year", "U, F \(\times\) yr")
local rl = cond("`r'" == "top1u", "Top 1 + univ. (main)", cond("`r'" == "top3", "First three pref.", "Program set"))

file open T using "$im_out/tables/im_d5_tm1_field_duration_`r'_`sl'.tex", write replace
file write T "\begin{tabular}{l*{9}{c}}" _n "\toprule" _n
file write T " & \multicolumn{3}{c}{All programs} & \multicolumn{3}{c}{Large programs} & \multicolumn{3}{c}{More selective programs} \\" _n
file write T "\cmidrule(lr){2-4}\cmidrule(lr){5-7}\cmidrule(lr){8-10}" _n
file write T "Program-year controls \(c_{pt}\)" _dup(3) " & \multicolumn{3}{c}{Yes}" " \\" _n
file write T "Time FE" _dup(3) " & \multicolumn{3}{c}{`tfe'}" " \\" _n
file write T "ROL FE" _dup(3) " & \multicolumn{3}{c}{`rl'}" " \\" _n
file write T "\midrule" _n
file write T "Seats in" _dup(3) " & \(t-1\) & \(t\) & Progr." " \\" _n
foreach sp in tot fld dur {
    if "`sp'" == "tot" local cells "0"
    if "`sp'" == "fld" {
        file write T "\midrule" _n "\multicolumn{10}{l}{\textit{By field}} \\" _n
        quietly levelsof cell if split == "fld", local(cells)
    }
    if "`sp'" == "dur" {
        file write T "\midrule" _n "\multicolumn{10}{l}{\textit{By formal duration}} \\" _n
        local cells "1 2 3"
    }
    if "`sp'" == "tot" file write T "\midrule" _n
    foreach c of local cells {
        quietly levelsof lab if split == "`sp'" & cell == `c', local(lab) clean
        file write T "`lab'"
        foreach g in all big sel {
            foreach k in -1 0 {
                cellv b `g' `sp' `c' `k'
                if `n' == 0 | missing(`val') {
                    file write T " & --"
                    continue
                }
                local b = `val'
                cellv p `g' `sp' `c' `k'
                stars `val' st
                file write T " & " %6.2f (`b') "`st'"
            }
            cellv nprog `g' `sp' `c' -1
            if `n' == 0 file write T " & --"
            else file write T " & " %4.0f (`val')
        }
        file write T " \\" _n
        foreach g in all big sel {
            foreach k in -1 0 {
                cellv b `g' `sp' `c' `k'
                local nob = `n' == 0 | missing(`val')
                cellv se `g' `sp' `c' `k'
                if `nob' file write T " & "
                else file write T " & (" %5.2f (`val') ")"
            }
            file write T " & "
        }
        file write T " \\" _n
    }
}
file write T "\bottomrule" _n "\end{tabular}" _n
file close T
}
}

di as result "61_design5_tm1_field_duration.do finished."
