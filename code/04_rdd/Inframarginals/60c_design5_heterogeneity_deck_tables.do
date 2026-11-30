/**********************************************************************
* 60c_design5_heterogeneity_deck_tables.do
*
* Design V (issue #10): compact deck versions of the heterogeneity
* tables of 60 (program size) and 60b (selectivity terciles). Same
* columns as the full tables (ROL FE x specifications (b), (c)); rows
* limited to graduation in the enrolled program and in any university,
* the group difference, the first stage and the number of students.
* No estimation: reads the csv files of 60 and 60b.
*
*   2SLS : n_pt instrumented by Z_pt, pp per ten entrants, estimated
*          separately in each group; individual controls, program-year
*          controls, program and ROL FE; (b) year FE, (c) university x
*          year and field x year FE; SE clustered by program-year
*   size : mean entrants of the program in 2007-2016, below / above the
*          median program (60)
*   selectivity: terciles of the program's mean PSU of admitted
*          applicants, measured in 2007-2009 (first three years for
*          later programs); 2SLS on cohorts 2007-2016 (60b, panel A)
*
* Outputs (output/inframarginal/tables/):
*   im_d5_het_size_deck.tex, im_d5_het_sel_deck.tex (admitted PSU),
*   im_d5_het_cut_deck.tex (selectivity terciles by admission cutoff)
*
* Inputs: im_d5_het_size_sel.csv (60), im_d5_het_sel_terciles.csv (60b)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"
local T "$im_out/tables"

capture program drop stars
program define stars
    args p name
    c_local `name' = cond(`p' < 0.01, "\sym{***}", cond(`p' < 0.05, "\sym{**}", cond(`p' < 0.10, "\sym{*}", "")))
end

capture program drop cell
program define cell
    args var v o k
    quietly summarize `var' if v == `v' & outcome == "`o'" & k == `k'
    c_local val = r(mean)
end

capture program drop header
program define header
    args h
    file write `h' "\begin{tabular}{l*{6}{c}}" _n "\toprule" _n
    file write `h' "ROL FE & \multicolumn{2}{c}{Top 1 + univ. (main)} & \multicolumn{2}{c}{First three pref.} & \multicolumn{2}{c}{Program set} \\" _n
    file write `h' "\cmidrule(lr){2-3}\cmidrule(lr){4-5}\cmidrule(lr){6-7}" _n
    file write `h' "Program-year controls" _dup(6) " & Yes" " \\" _n
    file write `h' "Time FE" _dup(3) " & Year & U, F \(\times\) yr" " \\" _n
end

capture program drop rowpair
program define rowpair
    * coefficient row with stars and SE row; args: handle label var pvar sevar v outcome
    args h lab var pvar sevar v o
    file write `h' "\quad `lab'"
    forvalues k = 1/6 {
        cell `var' `v' `o' `k'
        local b = `val'
        cell `pvar' `v' `o' `k'
        stars `val' st
        file write `h' " & " %6.3f (`b') "`st'"
    }
    file write `h' " \\" _n
    forvalues k = 1/6 {
        cell `sevar' `v' `o' `k'
        file write `h' " & (" %5.3f (`val') ")"
    }
    file write `h' " \\" _n
end

foreach tb in size sel cut {
    if "`tb'" == "size" {
        import delimited using "`T'/im_d5_het_size_sel.csv", clear case(preserve) stringcols(1 3 5)
        keep if g == "big"
        local vs "0 1"
        local vd 1
        local l0 "Small (below median)"
        local l1 "Large (above median)"
        local ld "Difference large \(-\) small"
    }
    else {
        import delimited using "`T'/im_d5_het_sel_terciles.csv", clear case(preserve) stringcols(1 3 5)
        keep if g == cond("`tb'" == "sel", "adm", "cut")
        local vs "1 2 3"
        local vd 3
        local l1 "Tercile 1 (least selective)"
        local l2 "Tercile 2"
        local l3 "Tercile 3 (most selective)"
        local ld "Difference T3 \(-\) T1"
    }
    keep if inlist(outcome, "program", "uni")
    gen byte k = 2 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec - 1

    file open D using "`T'/im_d5_het_`tb'_deck.tex", write replace
    header D
    foreach o in program uni {
        local ol = cond("`o'" == "program", "2SLS: graduation, enrolled program (pp per ten entrants)", "2SLS: graduation, any university (pp per ten entrants)")
        file write D "\midrule" _n "\multicolumn{7}{l}{\textit{`ol'}} \\" _n
        foreach v of local vs {
            rowpair D "`l`v''" iv ivp ivse `v' `o'
        }
        rowpair D "`ld'" d dp dse `vd' `o'
    }
    file write D "\midrule" _n "\multicolumn{7}{l}{\textit{First stage: entrants per seat [KP F]}} \\" _n
    foreach v of local vs {
        file write D "\quad `l`v''"
        forvalues k = 1/6 {
            cell fs `v' program `k'
            local b = `val'
            cell F `v' program `k'
            file write D " & " %5.3f (`b') " [" %4.0f (`val') "]"
        }
        file write D " \\" _n
    }
    file write D "\midrule" _n "\multicolumn{7}{l}{\textit{Students}} \\" _n
    foreach v of local vs {
        file write D "\quad `l`v''"
        forvalues k = 1/6 {
            cell N `v' program `k'
            file write D " & " %9.0fc (`val')
        }
        file write D " \\" _n
    }
    file write D "\bottomrule" _n "\end{tabular}" _n
    file close D
}

di as result "60c_design5_heterogeneity_deck_tables.do finished."
