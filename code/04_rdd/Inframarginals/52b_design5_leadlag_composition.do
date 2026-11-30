/**********************************************************************
* 52b_design5_leadlag_composition.do
*
* 2026-11-24 meeting (issue #10): "PSU score as the dependent variable in
* the event-study figure, to check whether better students drive the
* graduation result". Same distributed lag as 52 (seats of t-3..t+3
* jointly), with the composition of the entering cohort as outcome:
*
*   x_i = sum_k gamma_k Z_p,t+k/10 + [c_pt] + phi_p +
*         [phi_t | phi_u(p)t + phi_f(p)t] + phi_ROL(i) + e_i
*
*   x      : PSU language+math (points); NEM (points); predicted
*            graduation from the enrolled program within 8 years (pp),
*            fitted on PSU, NEM, female, private-paid and municipal
*            school (as 40c/55). No individual controls: these are the
*            student's own characteristics.
*   ROL FE : 1st preference + set of universities (main), first three
*            preferences, set of programs
*   specifications: (s1) program + year FE; (s2) + demand in t-1,
*            accreditation and tuition (results slide, spec. (b));
*            (s3) (s2) with university x year and field x year FE
*            (spec. (c))
*   Z      : TOTAL_CUPOS from the Oferta Academica 2007-2019 (as 52);
*            cohorts 2010-2016 keep all seven terms
*   SE     : clustered by program-year
*
* Outputs: output/inframarginal/tables/im_d5_leadlag_composition.csv
*          output/inframarginal/figures/im_d5_leadlag_{psu,nem,yhat}_s{1,2,3}.pdf
*
* Inputs: as 52 (design5_individual, Oferta Academica 2007-2019,
*         program_year_controls_2007_2016)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"
cap mkdir "$im_out/tables"
cap mkdir "$im_out/figures"

use grad_year using "$processed/check_06b_titulados_all.dta", clear
quietly summarize grad_year
local last_cohort = r(max) - 8

/**********************************************************************
* 1. Instrument leads and lags (as 52)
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
* 2. Sample (as 52), outcomes, program-year controls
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

* predicted graduation (as 40c/55)
quietly reg y_program psu_lm nem female priv mun
predict double yhat if e(sample)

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
local ct1 ""
local ct2 "`cpt'"
local ct3 "`cpt'"

/**********************************************************************
* 3. Distributed lag t-3..t+3
**********************************************************************/

local terms "Zm3 Zm2 Zm1 Z10 Zp1 Zp2 Zp3"
tempname P
tempfile res
postfile `P' str6 rol byte spec str16 dv int k double(b se p mean) long N using `res', replace
foreach r in top1u top3 set {
    forvalues s = 1/3 {
        foreach dv in psu_lm nem yhat {
            quietly reghdfe `dv' `terms' `ct`s'', absorb(`fe`s'' rol_`r') vce(cluster pt)
            local df = e(df_r)
            local N  = e(N)
            tempvar es
            gen byte `es' = e(sample)
            quietly summarize `dv' if `es'
            local m = r(mean)
            drop `es'
            local k = -3
            foreach v of local terms {
                post `P' ("`r'") (`s') ("`dv'") (`k') (_b[`v']) (_se[`v']) ///
                    (2 * ttail(`df', abs(_b[`v'] / _se[`v']))) (`m') (`N')
                local ++k
            }
            quietly test Zm3 Zm2 Zm1
            post `P' ("`r'") (`s') ("`dv'") (-9) (r(F)) (.) (r(p)) (`m') (`N')
            quietly test Zp1 Zp2 Zp3
            post `P' ("`r'") (`s') ("`dv'") (9) (r(F)) (.) (r(p)) (`m') (`N')
            di as result "`r' s`s' `dv': t-1 " %7.3f _b[Zm1] " (" %6.3f _se[Zm1] ///
                ")  t " %7.3f _b[Z10] " (" %6.3f _se[Z10] ")  N=" `N'
        }
    }
}
postclose `P'

use `res', clear
export delimited using "$im_out/tables/im_d5_leadlag_composition.csv", replace

/**********************************************************************
* 4. Figures: one per outcome and specification, three ROL FE (as 52)
**********************************************************************/

keep if inrange(k, -3, 3)
gen double lo = b - 1.96 * se
gen double hi = b + 1.96 * se
gen double kx = k + cond(rol == "top1u", -0.22, cond(rol == "top3", 0, 0.22))
forvalues s = 1/3 {
    foreach dv in psu_lm nem yhat {
        local nm = cond("`dv'" == "psu_lm", "psu", cond("`dv'" == "nem", "nem", "yhat"))
        local yt = cond("`dv'" == "psu_lm", "Change in PSU (points)", ///
            cond("`dv'" == "nem", "Change in NEM (points)", "Change in predicted graduation (pp)"))
        * predicted graduation on the y-axis of the graduation figures of 52,
        * so the two can be compared by eye
        local ys = cond("`dv'" == "yhat", "-1(1)3", "")
        local yr = cond("`dv'" == "yhat", "yscale(range(-1 3))", "")
        twoway (rcap lo hi kx if dv == "`dv'" & spec == `s' & rol == "top1u", lcolor(navy%70) lwidth(medthick)) ///
               (rcap lo hi kx if dv == "`dv'" & spec == `s' & rol == "top3", lcolor(dkorange%70) lwidth(medthick)) ///
               (rcap lo hi kx if dv == "`dv'" & spec == `s' & rol == "set", lcolor(forest_green%70) lwidth(medthick)) ///
               (scatter b kx if dv == "`dv'" & spec == `s' & rol == "top1u", mcolor(navy) msymbol(circle) msize(large)) ///
               (scatter b kx if dv == "`dv'" & spec == `s' & rol == "top3", mcolor(dkorange) msymbol(diamond) msize(large)) ///
               (scatter b kx if dv == "`dv'" & spec == `s' & rol == "set", mcolor(forest_green) msymbol(triangle) msize(large)), ///
            yline(0, lcolor(gs8) lpattern(dash)) xline(0, lcolor(gs14) lwidth(vthick)) ///
            xlabel(-3 "t-3" -2 "t-2" -1 "t-1" 0 "t (own)" 1 "t+1" 2 "t+2" 3 "t+3", labsize(large)) ///
            xscale(range(-3.5 3.5)) xtitle("Year of the 10 extra seats (relative to entry year t)", size(large)) ///
            ylabel(`ys', labsize(large) angle(0) nogrid) `yr' ytitle("`yt'", size(large)) ///
            legend(order(4 "Top 1 + univ. (main)" 5 "First three" 6 "Program set") rows(1) size(medlarge) position(6)) ///
            graphregion(color(white)) plotregion(color(white))
        graph export "$im_out/figures/im_d5_leadlag_`nm'_s`s'.pdf", replace
    }
}

di as result "52b_design5_leadlag_composition.do finished."
