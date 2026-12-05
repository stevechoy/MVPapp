# Models from publications

When the user gives a link, a DOI or a PubMed (Central) id for a published model. (For a paper
attached to the conversation, see "Your own model" in the main guide.)

1. **Get it:** `mvp_fetch_paper(source)` (R and MCP). It downloads the paper's text and its
   supplementary files (open-access papers via Europe PMC; otherwise the publisher's PDF if the
   user's computer has access), unpacks them and lists the model files. Use it before reading
   publisher or PubMed Central pages yourself: they often block automated access.
2. **Pick the model:** prefer model code from the supplement (a NONMEM control stream with its
   `.ext`, or mrgsolve code) over a description in the paper; NONMEM code in a Word file is
   translated like an attachment. With several models (base and final, adults and children),
   use the final model and say which file or table you used. With only the paper text,
   translate the final model from it (parameter table, equations, covariate effects).
3. **Take the defaults from the study design** (Methods), unless the user said otherwise, and
   say where each came from ("Methods, Study design"; "Table 1"):
   - **Dosing:** the regimen studied: dose, route, infusion duration, interval, number of doses
     or cycles, loading doses, weight-based dosing. With several dose levels, use the one the
     user named, else the recommended or highest, or compare them; say which.
   - **Patients:** healthy volunteers or patients; age and weight ranges (the closest database:
     NHANES adults or children, CDC/WHO children); the share of women; covariates the model uses,
     from the demographics table (e.g. creatinine clearance mean and SD as a normal covariate; a
     median and range as a lognormal or uniform approximation: say so). Number of subjects: the
     study's, or 500 for smooth intervals.
   - **Duration:** the study's treatment duration, or until steady state if that is longer.
   - **Sampling:** simulate a dense grid over the periods the PK sampling schedule covers (e.g.
     every 0.5 h, or about a twentieth of the dosing interval), and use the study's exact times
     as custom times when the user wants results comparable with the study (e.g. concentrations
     at the study's visits). Without a schedule, use a dense grid. Report the study's schedule.
4. **Check against the paper:** typical values and units (mg vs nmol, L vs mL, hours vs days),
   covariate reference values (e.g. 70 kg), and, if the paper reports exposures (Cmax, AUC,
   trough, half-life), compare your simulation with them and report the comparison. If the
   paper's own numbers disagree, say so rather than adjusting the model.
5. **If it fails:**
   - **Europe PMC not reachable** (the result says `www.ebi.ac.uk` could not be reached, e.g. a
     code sandbox or a company network that only allows some sites): if you can read web pages
     yourself (a web search or fetch tool, which may not have the sandbox's limits), read the
     open-access paper (its Europe PMC, PubMed Central or publisher page) and continue as for an
     attached paper. Supplementary model files usually cannot be read that way: ask the user for
     them by name ("the supplementary NONMEM control stream and its .ext"), and meanwhile
     translate from the text if the paper has the parameter table. Say what you read and where.
   - **Paywalled or nothing found:** say what was found and ask the user for the PDF and
     supplementary files (attach them or give their location).
   - An administrator can allow `www.ebi.ac.uk` for code execution (in Claude, the app's network
     settings; in an organisation account, Organization settings > Capabilities).

**Example.** "Simulate the model from https://doi.org/<the paper's DOI> with the dosing they
studied": fetch it and say what was found (e.g. a NONMEM control stream and its `.ext`); load
the control stream with its `.ext` (or translate the final model from the text); from the
Methods take the regimen (e.g. 10 mg/kg IV over 1 h every 2 weeks for 12 weeks), the population
(e.g. adults 18-75 years, 40% women) and the sampling schedule; simulate on a dense grid; report
the model used, each default with its source, and the comparison with the paper's exposures.
