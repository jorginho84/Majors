/**********************************************************************
* 58b_design5_transfers_retakes_deck.do
*
* Design V (issue #10): compact deck version of the 58 table (program
* switching and PSU retakes as 2SLS outcomes). Same columns (ROL FE x
* specifications (a), (b), (c)); key rows only, with the outcome mean in
* its own column. No estimation: reads im_d5_transfers_retakes.csv (58).
*
*   rows : switched program in t+1; of which to another institution;
*          switched in t+1 or t+2; not enrolled in t+1; took the PSU in
*          t+1 or t+2; registered for the PSU in t+1 or t+2
*   2SLS : n_pt instrumented by Z_pt, pp per ten entrants; SE clustered
*          by program-year
*
* Output (output/inframarginal/tables/): im_d5_transfers_retakes_deck.tex
*
* Input: im_d5_transfers_retakes.csv (58)
**********************************************************************/

clear all
set more off
do "code/config.do"

global im_out "$output/inframarginal"
local T "$im_out/tables"

import delimited using "`T'/im_d5_transfers_retakes.csv", clear case(preserve) stringcols(1 3)
* main, first three, program set (the csv also has the DEMRE-code-only
* robustness rows, rol == "top1u_d")
keep if inlist(rol, "top1u", "top3", "set")
gen byte c = 3 * (cond(rol == "top1u", 1, cond(rol == "top3", 2, 3)) - 1) + spec

local l_switch_1     "Switched program, \(t+1\)"
local l_switch_ext_1 "\quad to another institution, \(t+1\)"
local l_switch_2y    "Switched program, \(t+1\) or \(t+2\)"
local l_out_1        "Not enrolled, \(t+1\)"
local l_retake_2y    "Took the PSU (valid score), \(t+1\) or \(t+2\)"
local l_reg_2y       "Registered for the PSU, \(t+1\) or \(t+2\)"

file open D using "`T'/im_d5_transfers_retakes_deck.tex", write replace
file write D "\begin{tabular}{lc*{9}{c}}" _n "\toprule" _n
file write D "ROL FE & & \multicolumn{3}{c}{Top 1 + univ. (main)} & \multicolumn{3}{c}{First three pref.} & \multicolumn{3}{c}{Program set} \\" _n
file write D "\cmidrule(lr){3-5}\cmidrule(lr){6-8}\cmidrule(lr){9-11}" _n
file write D " & Mean (\%)" _dup(3) " & (a) & (b) & (c)" " \\" _n
file write D "Program-year controls & " _dup(3) " & -- & Yes & Yes" " \\" _n
file write D "Time FE & " _dup(3) " & Year & Year & U, F \(\times\) yr" " \\" _n
foreach o in switch_1 switch_ext_1 switch_2y out_1 retake_2y reg_2y {
    if "`o'" == "switch_1"  file write D "\midrule" _n "\multicolumn{11}{l}{\textit{Switching and enrollment (students enrolled in the program in \(t\))}} \\" _n
    if "`o'" == "retake_2y" file write D "\midrule" _n "\multicolumn{11}{l}{\textit{PSU retake (all students)}} \\" _n
    quietly summarize ym if outcome == "`o'" & c == 1
    file write D "`l_`o''" " & " %4.1f (r(mean))
    forvalues c = 1/9 {
        quietly summarize iv if outcome == "`o'" & c == `c'
        local b = r(mean)
        quietly summarize ivp if outcome == "`o'" & c == `c'
        local st = cond(r(mean) < 0.01, "\sym{***}", cond(r(mean) < 0.05, "\sym{**}", cond(r(mean) < 0.10, "\sym{*}", "")))
        file write D " & " %6.3f (`b') "`st'"
    }
    file write D " \\" _n " & "
    forvalues c = 1/9 {
        quietly summarize ivse if outcome == "`o'" & c == `c'
        file write D " & (" %5.3f (r(mean)) ")"
    }
    file write D " \\" _n
}
file write D "\bottomrule" _n "\end{tabular}" _n
file close D

di as result "58b_design5_transfers_retakes_deck.do finished."
