# Project to-dos

## Open
- [ ] Share the GitHub repo link with the full team — created 2026-10-15 · status: Not started
- [ ] Add a geographic-distance kernel to the Design III exposure measure — created 2026-10-15 · status: Not started
- [ ] Revisit the RDD framing to align with the high-return program narrative — created 2026-10-15 · status: Not started
- [ ] Review a Chris Walters-style reallocation paper — created 2026-10-15 · status: Not started
- [ ] Re-run the value-added figures with institution-only fixed effects — created 2026-10-27 · issue #9 · status: Not started
- [ ] Add a motivating figure: program returns vs. average change in program size over 10–15 years — created 2026-10-27 · issue #9 · status: Not started
- [ ] Validate program VA within the RD bandwidth against RD jumps (tax-authority earnings as a possible source) — created 2026-10-27 · issue #9 · status: Not started
- [ ] Look up and compare the Mata–Viera value-added paper — created 2026-10-27 · status: Not started
- [ ] Prepare quartile-level program VA estimates from Central Bank earnings — created 2026-11-17 · issues #9, #11 · status: Not started
- [ ] Follow up with the Ministry of Labor contact on data access — created 2026-11-17 · status: In progress · still no reply as of 2026-11-24 (co-author busy with congressional legislation)
- [ ] Research institutional transfer rules in the study period (2007–2018), to read the transfer outcomes — created 2026-11-24 · issue #10 · status: Not started · split from the transfer and PSU retake to-do, whose outcomes are done
- [ ] Send Emilio the value-added specification by email — created 2026-11-24 · issue #9 · status: Not started

## Done
- [x] Determine which program-year (CPT) control drives the balance improvement (one at a time vs. all at once) — created 2026-11-24 · closed 2026-11-30 · issue #10 · evidence: `56_design5_balance_cpt_onebyone.do`; log applicants in t−1 and years of institutional accreditation do what all ten controls do (balance and 2SLS with the two: `62_design5_two_controls.do`, `62b_design5_balance_two_controls.do`)
- [x] 2SLS heterogeneity by program size (above/below median enrollment) — created 2026-11-24 · closed 2026-11-30 · issue #10 · evidence: `60_design5_heterogeneity_size_selectivity.do`, `60c_design5_heterogeneity_deck_tables.do`; also by selectivity terciles measured in 2007–2009 (`60b_design5_heterogeneity_selectivity_terciles.do`)
- [x] Re-run balance and main specs controlling for PSU quantiles (5 or 10) instead of the raw score — created 2026-11-24 · closed 2026-11-30 · issue #10 · evidence: `59_design5_psu_quantiles.do` (2SLS), `59b_design5_balance_psu_quantiles.do` (balance), `59c_design5_balance_index_psu_quantiles.do` (index built with PSU quantiles)
- [x] Add PSU score (language and math) as the dependent variable in the event-study figure — created 2026-11-24 · closed 2026-11-30 · issue #10 · evidence: `52b_design5_leadlag_composition.do` (distributed lag with PSU, NEM and predicted graduation of the entering cohort)
- [x] Investigate transfer and PSU retake as 2SLS outcomes (transfer dummy within first 2 years; PSU retake probability) — created 2026-11-24 · closed 2026-11-30 · issue #10 · evidence: `02_build/22_build_design5_transfers_retakes.do`, `58_design5_transfers_retakes.do`, `58b_design5_transfers_retakes_deck.do`, `58c_design5_transfers_retakes_byyear.do` (PSU retake = valid score: language-math and at least one elective); the transfer-rules part stays open
- [x] Re-run balance table columns 1–3 on the non-singleton sample (same-sample ROL diagnostic) — created 2026-11-17 · closed 2026-11-24 · issue #10 · evidence: `51_design5_balance_rolctrl.do` (`c97064c`); columns (2)–(6) share the same non-singleton students for each ROL FE
- [x] Re-estimate the university expenditure regressions in levels with university and year FE — created 2026-11-17 · closed 2026-11-24 · issue #10 · evidence: `49_finance_seats_levels.do`, `im_fin_seats_levels.tex` (`c97064c`)
- [x] (Tentative) Add expenditure per student as a control in the Design V balance specification — created 2026-11-17 · closed 2026-11-24 · issue #10 · evidence: finance variables built in `02_build/20_build_program_year_controls.do` (`51_design5_balance_rolctrl.do` does not use them; corrected 2026-11-30)
- [x] Ask Agustín for program-level average earnings from Central Bank data — created 2026-11-10 · closed 2026-11-17 · issues #9, #11 · evidence: discussed with Agustín (`docs/meetings/2026-11-17.md`); program-level estimates are not disclosable, replaced by the quartile-level to-do
- [x] Re-run the Design V balance table controlling for PSU score (and PSU deciles) — created 2026-11-10 · closed 2026-11-12 · issue #10 · evidence: `40b_design5_balance_psu.do`, `im_d5_balance_psu.tex` (`4528844`); the imbalance persists once PSU is controlled for. Follow-up: no-controls vs. ROL FE balance in `47_design5_balance_noctrl.do` (`2ba21c1`)
- [x] Verify the balance table: program-year clustering, school-type shares that don't sum to 100%, units of the private-subsidized coefficient — created 2026-11-10 · closed 2026-11-12 · issue #10 · evidence: issue #10 comment of 2026-11-12. SEs were already clustered by program-year; the missing ~2.2% are delegated-administration schools (omitted category); coefficients are pp per ten seats, now stated in the table notes (`4528844`)
- [x] Look up university financial statements from the Superintendencia de Educación Superior (revenue channel behind the T−1 graduation coefficient) — created 2026-11-10 · closed 2026-11-16 · issues #8, #10 · evidence: `01_clean/08_clean_ses_finance.do`, `02_build/17`, `45_finance_seats_rf.do`, `im_fin_seats_rf.tex` (`6d5e45c`); no revenue channel found. `40c_design5_leadlag_uniyear.do` shows the T−1 coefficient survives university × year and field × year FE
- [x] Send the labor market data request to the Ministry of Labor — created 2026-10-15 · closed 2026-11-10 · evidence: email sent to the Ministry contact before the 2026-11-10 meeting (`docs/meetings/2026-11-10.md`); proposal in `docs/mintrab/`
- [x] Run placebo checks on the characteristics of inframarginal students (PSU and SES vs. Z; leads/lags t−3 to t+3) — created 2026-10-27 · closed 2026-11-09 · issues #8, #10 · evidence: `40_design5_placebo.do` (`5fc0a8d`, `1626a2e`), `im_d5_placebo_balance.tex`, `im_d5_leadlag_*.pdf`
- [x] Try alternative ROL groupings for Design V — created 2026-10-27 · closed 2026-11-09 · issue #8 · evidence: `16b` + `41_design5_rol_groupings.do` (`5fc0a8d`); field-based groupings gave the same answer and were dropped in `1626a2e` in favor of a seven-definition ROL ladder (`im_d5_rolgroups*.tex`, `42_design5_balance_rolgroups.do`)
- [x] Try a log-log specification for Design I (done as first differences of logs) — created 2026-10-15 · done 2026-10-19 · status: Done; slide "Design I: first differences of logs" (`35_design1_dlogs.do`). The levels with program FE and log-log version (issue #7) was dropped and its script and table removed.
- [x] Run the individual-level inframarginal design with application-portfolio (ROL) fixed effects (Design V) — created 2026-10-20 · done 2026-10-20 · issue #8 · status: Done; estimates and balance/placebo posted on the issue. Note: the placebo with next-year vacancies flags within-program trends, so how to absorb them is still open on #8.
  Original email that motivated it:
  > We are currently using program-level data, not individual-level outcomes, but I don't see why we can't run regressions at the individual level. Let Y_i = 1 if I graduates within 8 years
  >
  > Y_i = \beta_0 + \beta_1 n_{ipt} + x_{ipt}'\beta_2 + \phi_p + \phi_{ROL(i)} + eps_{ipt}
  > n_{ipt} = \alpha_0 + \alpha_1 Z_{ipt}  + x_{ipt}'\alpha_2 + \psi_p + \psi_{ROL(i)} + nu_{ipt}
  >
  > Here are some comparisons with inframarginal design 1:
  > It exploits the same variation--changes in Z_{ipt} over time within a program.
  > It allows us to control for more stuff that might affect graduation: individual-level covariates like PSU scores and SES, for example
  > If we include fixed effects for the application portfolio (\phi_{ROL(i)}) this arguably controls for preferences for college attendance. Among individuals who applied to the same set of schools, do the ones who attended when the cohort was larger graduate at lower rates?
  > There may be a timing assumption we can exploit. Because the 1st stage (2nd equation above) controls for \psi_p, the identifying variation is coming from changes in Z_{ipt} over time around the program's historic mean. If students know the historic mean, but they don't know the year-to-year variation when they apply (maybe vacancies are submitted to the mechanism after application) then variation in Z_{ipt} is likely to be exogenous.
  > This is a big regression with a lot of fixed effects. Maybe start with a 20% sample?
  > Make sure to cluster SEs by the year or program-year
  > We will want to estimate these on only the inframarginal students.

## Dropped
- Update the team on the Ministry of Labor response — dropped 2026-11-17 · reason: no reply yet; replaced by the follow-up to-do
