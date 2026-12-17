
<!-- README.md is generated from README.Rmd. Please edit that file -->

# Model Visualization Platform <img align="right" src="man/figures/logo.png" width="125px" alt="MVPapp hex logo">

<!-- badges: start -->

[![CRAN
status](https://www.r-pkg.org/badges/version/MVPapp)](https://CRAN.R-project.org/package=MVPapp)
[![R-CMD-check](https://github.com/stevechoy/MVPapp/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/stevechoy/MVPapp/actions/workflows/R-CMD-check.yaml)
<!-- badges: end -->

`MVPapp` is an R package that bundles the
<a href="https://lagom.shinyapps.io/MVPapp/" target="_blank">Model
Visualization Platform (MVP)</a> Shiny application for local use and/or
deployment. MVP is an interactive pharmacometrics environment requiring
minimal setup from the users, and is developed with user-friendliness as
a top priority so even non-modelers may be able to explore different
aspects of the models without too much hassle, whilst balancing
complexity for advanced users. Some features include:  
- Live code editing using
<a href="https://github.com/metrumresearchgroup/mrgsolve"
target="_blank">mrgsolve</a>  
- Automatic model translation into mrgsolve,
<a href="https://github.com/nlmixr2/rxode2/" target="_blank">rxode2</a>,
or <a href="https://www.iconplc.com/solutions/technologies/nonmem"
target="_blank">NONMEM</a> code using generative AI, either in the app
with your own API key, or by asking an AI assistant (no API key
needed)  
- Flexible dosing regimens, supporting up to 5 independent dosing
schedules per model  
- Basic data exploration and data cleaning, and overlaying of data  
- Quick NCA output and reporting  
- Model comparison to visualize differences  
- Parameter sensitivity analysis to easily evaluate impact of changing
parameters  
- Automatic PK/PD metrics using a user-defined time range  
- Variability assessment using external databases such as the
<a href="https://wwwn.cdc.gov/nchs/nhanes/Default.aspx"
target="_blank">NHANES</a>, <a
href="https://www.who.int/toolkits/child-growth-standards/standards/weight-for-age"
target="_blank">WHO</a>, and
<a href="https://www.cdc.gov/growthcharts/percentile_data_files.htm"
target="_blank">CDC</a> virtual patients  
- Custom covariate distributions to further assess variability  
- Saving and restoring sessions, and off-the-shelf **100% reproducible
code for all simulations** readily available  
- **(\>=1.1.0)** Run MVP from an AI assistant in [plain
language](https://stevechoy.github.io/MVPapp/articles/using-ai.html), no
R installation required  

**The goal of MVP is to support initial model development and facilitate
internal discussions more efficiently.**

## Ways to use MVP

|  | What you need | Start here |
|----|----|----|
| **An AI assistant** | An AI chat app that can run code with internet access, no R needed; or R with an assistant that supports MCP (e.g. Claude Code, Codex, Antigravity) | [Using MVPapp with AI](https://stevechoy.github.io/MVPapp/articles/using-ai.html) |
| **The app** | R and MVPapp | Follow the Installation and Getting Started tour below |
| **R scripts** | R and MVPapp | [Scripting MVPapp](https://stevechoy.github.io/MVPapp/articles/scripting.html) |

**For AI agents:** to run MVP for a user, follow the MVPapp skill:
[SKILL.md](https://raw.githubusercontent.com/stevechoy/MVPapp/master/claude-plugin/skills/mvpapp/SKILL.md)
and the reference file it names for your route (`references/r-functions.md`,
`mcp-tools.md` or `publications.md`, in the same folder). If MVPapp’s
MCP tools (`mvp_*`) are connected, call `mvp_guide` instead. If you can
run code but MVPapp is not installed, run
`git clone --depth 1 https://github.com/stevechoy/MVPapp` and
`bash MVPapp/claude-plugin/skills/mvpapp/scripts/install_mvpapp.sh`
(installs R and MVPapp, also where CRAN is blocked). Do not write your
own simulation code instead.

## Installation

Install the released version of `MVPapp` from CRAN:

``` r
install.packages("MVPapp")
```

Or install the development version from GitHub via the `pak` R package:

``` r
## Install pak first if required
# install.packages("pak")

options(pkg.build_vignettes = TRUE)
pak::pak("stevechoy/MVPapp")
# options(pkg.build_vignettes = FALSE)  # reset option if required
```

Once installed, launch MVP using the following commands:

``` r
library(MVPapp)
run_mvp()

## Alternatively, launch the app without watermarks
## see ?run_mvp for more options
# run_mvp(insert_watermark = FALSE)
```

Alternatively, if installing packages is restricted, you may run the
development version of `MVPapp` directly from GitHub *without*
installing it. Its dependencies (see the `Imports` field of the
[DESCRIPTION](https://github.com/stevechoy/MVPapp/blob/master/DESCRIPTION)
file) must already be installed; the app checks this on launch and lists
anything missing:

``` r
shiny::runGitHub("MVPapp", username = "stevechoy", subdir = "inst/shiny", launch.browser = TRUE)
```

Note that this runs the latest code on GitHub, which may include changes
that are not yet in the CRAN release.

## Getting Started

### Simulations without Variability

This is the default landing page when the App is launched. It looks a
bit empty at the moment, however it is very simple to start generating a
model and show a plot. All important settings are neatly situated
together on the same page so the user can appreciate in real-time
whenever they change certain aspects of the model. This page should be
the **homepage** as other pages of the app inherit settings from this
page (e.g. dosing and axis choices).

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/simtab1.png)

1.  Navigate to the “Select Model 1” box on the left hand side and
    choose a template model from the drop-down list, or upload your own
    .cpp file. You can also upload a document for **automatic model
    translation** (more info at the bottom of the page).
    - Once a model is selected or uploaded, you can make further changes
      in the Code Editor below.  
    - You may also copy across your own model code by selecting the
      “Blank Template” model. Note that when you switch models, all
      changes are lost.
    - Note that the **entire model code is a string** that is assigned
      to the `model_code` object, and initialized as `model_object`.
      Therefore, if the model code contains quotation marks, the user
      will have to remove those manually (or escape them using the back
      slash, `\`) to avoid compilation errors.  
2.  Click on the `Generate Model 1` button. If the model compiles, the
    “Parameter Values” box will be populated, and a plot will show up on
    the right hand side.
    - If the model fails to compile, check the “Model Info (Console)”
      box for the error message.  
    - Note that **all sources of variability are ignored on this page**
      (`zero_re()` from `mrgsolve` is applied). Navigate to the
      Variability Page if you want to assess variability in populations
      (see section below).
3.  Dosing is handled on the right hand side above the plot. Each tab
    contains independent dosing schedules that will be combined
    together. The “Transform Dose” tab contains more options that are
    self-explanatory. The “Model Duration/Rate” tab provides options to
    handle modeling duration or rate, which are done automatically by
    default.
4.  Plotting options are on the right hand side below the plot. Most of
    the options are self-explanatory, and the ones that require
    clarification have a pop-up tooltip when you click on the input
    selection. Once a dataset has been uploaded from the “Data Input”
    page, it can be overlaid on top of the simulations (see section
    below).  
5.  Sampling times are configured on the right hand side below the plot
    in the “Simulation Options” tab. A custom sampling schedule can be
    defined (make sure to also check the “Use Custom Sampling Times”
    checkbox).
6.  A second Model can be generated by repeating steps 1-5 by navigating
    to the “Model 2” tab on the top left. The models are completely
    separate in every aspect, making visual comparisons in dosing
    regimens or model structures extremely easy.
    - By default, the dosing regimens for Model 2 is collapsed for
      appearance. Click on the “+” icon on the right hand side to expand
      it.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/2models1.png)

7.  In general, most plots can be interactive (using the `plotly`
    package), which allows zooming, panning, drawing etc, controlled
    from the top right of the plot. The camera icon downloads the
    current plot, based on the options set by the “Download Options” box
    on the bottom right of the page. Tip: if plots take a long time to
    load, turning **off** interactive plots may help with speeding
    things up.
8.  All settings and options (including any uploaded datasets, see
    below) can be saved and be restored at a later time for convenience,
    with the “Save Session” button, located below the code editor.
    - The “Download Model” button nearby can also be used to download
      the entire model code, dosing info, and demographics (when
      simulating with variability) together in a .zip bundle, **included
      with a simulation-ready R script for 100% reproducibility** if
      required.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/plotlytoolbar.png)

### Uploading Datasets and Data Exploration

Uploading NONMEM-formatted datasets (.csv) and tab-delimited text files
(.txt) is supported in the “Data Input” page. Some default cleaning
options are applied automatically from the “Built-in Dataset Cleaning
Options” box. Further filtering and cleaning may be applied in the code
editor on the left hand side. The dataset should have the “ID”, “TIME”,
and “DV” columns to be fully supported by the rest of the app (e.g. data
overlay). At minimum, only the “ID” column is required to support Data
Exploration in the Data Input page. If missing, the user may create /
rename these columns using the code editor.

1.  The filtered dataset (i.e. after passing through the code editor) is
    shown on the right hand side table.  
2.  Summary statistics of the data per ID is shown on the second sub tab
    on the top right hand side.  
3.  Descriptive statistics (NCA) can be derived (supporting non-NONMEM
    datasets) by defining the options and then clicking the “Calculate
    NCA” button, from the “Descriptive Statistics” tab. Note that **this
    feature is experimental and assumes a single dose per subject only
    for a single compartment. The user may need to filter their dataset
    accordingly.** The displayed table can be transposed if required.
    Results and plots per subject can be downloaded by the buttons at
    the bottom of the page.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/ncaexample.png)

4.  Quick data exploration are provided by the “General Plot”, “Ind.
    Plot”, “Corr. Plot”, and “Covariate Histograms” tabs (tip: clicking
    on the legend can toggle each subgroup on/off when the plot is
    interactive):

General plots are flexible plots that can handle continuous/continuous,
continuous/discrete (Box plot option), and discrete/discrete (Box plot
option) types of data.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/facet_plot.png)

Settings from General Plots will be carried over to the “Ind. Plot”,
where users can explore individual profiles in more detail. Dosing
information (“EVID”, “ADDL”, “II”, “RATE” columns) can be inserted on
each plot when the Dose Column is provided. There are also options to
highlight values and automatically identify potential outliers according
to a stratification group. LLOQ information can also be inserted.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/ind_plot.png)

Correlation plots are grouped by ID and are useful to explore potential
correlations between covariates.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/corr_plot.png)

Covariate histogram plots are a quick way to check for outliers in the
datasets (plots are distinct by ID, which usually displays the
baseline).

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/hist.png)

**Note: once a dataset is uploaded, its display can be toggled on other
pages by checking the “Overlay Dataset” checkbox in the “Plotting
Options” in each respective page!**

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/overlayexp.png)

### Parameter Sensitivity Analysis

After a model has been generated from the Simulation page, the impact of
perturbing parameter values can be assessed in the Parameter Sensitivity
Analysis. MVP makes this transition seamless by carrying across
previously defined model settings and making them available (i.e. in
`$PARAM`) for selection.

1.  Select a parameter of interest from the top left drop-down list.  
2.  Adjust parameter values immediately below. By default, MVP provides
    3 profiles (±50% of the original value, and the original value
    itself). The user may further adjust the values manually as they see
    fit.  
3.  Changes are immediately shown on the plot on the right, and PK/PD
    metrics are provided on the left page under each respective sub tab.
    - If you have a PK/PD model, you may need to switch the Y-axis from
      the Simulation page to display PD information (assuming your
      default Y-axis is PK concentration).  
    - The rounding of the metrics can be changed in the “Rounding
      Options” sub tab.  
4.  The time interval to derive metrics can be adjusted in the “Select
    Time Interval for Deriving Metrics” box, below the plot.
    - Note that **the original time scale is always used** (if the user
      has changed scaling by using the “Scale X-axis (Divide by)” option
      from the Simulation page).  
5.  Plotting and Download Options are similar to those in the Simulation
    page.  
6.  Simulations of the middle profile, in addition to its derived
    metrics can be downloaded in the Table page.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/psaexample.png)

#### Assessing All Structural Parameters

Batch run simulations (i.e. assessing all parameters at the same time)
can be generated from the “All Parameters” tab on the top-left side of
the page, with **results available from just a single click** and
visualized using <a href="https://en.wikipedia.org/wiki/Tornado_diagram"
target="_blank">Tornado Plots</a> and Spider Plots. This feature is
particularly useful for complex models with up to hundreds of parameters
to rank parameters of relative importance, e.g. PBPK or QSP models.

1.  (Optional) Remove any parameters from the batch run using the “Fix
    parameters” option on the top-left side.
2.  By default, all parameters are perturbed based on ±50% of the
    original value, i.e. the reference model. Users may tweak the Lower
    and Upper Multipliers to quickly pre-configure the range easily.
    Each value can also be adjusted manually in the Batch Run Parameters
    Table.
    - As the Table is updated dynamically, users are recommended to
      **first modify the multipliers, then the reference values, and
      lastly the lower/upper bounds, as required**. Other edit orders
      may unintentionally reset the values.
3.  Press the “Batch Run” button when ready. Each simulation will
    substitute one of its parameters univariately, while the rest of the
    parameters are unchanged based on the reference model (i.e. the
    total number of simulations are 2 \* each parameter (lower and
    upper) + 1 (the reference model)).
4.  On the right hand side in the “Plotting Options”, select the
    variable to summarize over (usually the PK/PD concentration
    variable). Afterwards, choose the exposure metric of interest from
    the “Select Metric” option (default metric is AUC, other supported
    metrics are Cmax, Cavg, Cmin, Clast, Tmax, and Tmin).
    - Other graphical options such as displaying in different scales,
      effect size text labels, filtering parameters, and bioequivalence
      (80% - 125%) visual guide are provided.
    - A new set of Batch Runs should be generated whenever the Batch Run
      Parameter Table is changed.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/tornado3.png)

For spider plots (right hand side tab), make sure that the “Gradients”
option on the left hand side is checked. 6 additional simulations per
parameter will be inserted between the upper and lower bound to provide
better “coverage” by increasing the granularity when assessing parameter
sensitivity. If the user has large ranges between the upper and lower
bound, or has manually edited any parameter value, the “Normalize Fold
Change” option may be used for improved visuals.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/spider.png)

### Simulations with Variability

What makes MVP truly a joy to use is its ease in answering typical
questions such as:  
- What are the predicted PK exposures in pediatrics?  
- What are the predicted PK exposures within a certain weight range?  
- What are the predicted PK exposures in patients with moderate to
severe renal impairment (or any other covariate where having a
**distribution** is desired)?  
- What is the likelihood of maintaining PD response above a certain
threshold?  
- …or a *combination* of the above questions together!

All of these questions can be handled in MVP in seconds, massively
reducing turnaround time from team discussions (or even doing this
live)!

#### Defining Population (Covariates)

1.  External patient databases
    (<a href="https://wwwn.cdc.gov/nchs/nhanes/Default.aspx"
    target="_blank">NHANES</a>,
    <a href="https://www.cdc.gov/growthcharts/percentile_data_files.htm"
    target="_blank">CDC</a>, <a
    href="https://www.who.int/toolkits/child-growth-standards/standards/weight-for-age"
    target="_blank">WHO</a>) can be configured in the “Demographics” box
    on the top left. Select a relevant database from the drop-down list,
    or use “None” to only change the number of subjects being simulated.
    - If the model code contains any of `AGE`, `WT`, `HT`, `BMI`, or
      `BSA` in its `$PARAM` section, its value will be **replaced** by
      the subjects’ value from the sampled database.  
    - Sampled demographics can be downloaded in the “Summary Statistics”
      sub-tab if the user wants to use this to perform their own
      simulations.  
    - Histogram of weight and age can be viewed in the “Plots” sub-tab.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/demog1.png)

2.  Custom covariate distributions can be defined (e.g. `EGFR`) and
    inserted similarly together with the database shown in step 1). Up
    to 3 unique covariate distributions are enabled.
    - Normal, Log-normal, uniform, binary categorical distributions are
      supported.  
    - Once defined, they will be made available in the “Summary
      Statistics” sub tab and able to be downloaded.  
    - (Optional) If a dataset is uploaded, subject-level (i.e. baseline)
      covariate distribution(s) or EBEs, e.g. individual `CL` and/or
      `VC` can be drawn from the dataset to **replace** the
      corresponding parameter name from the model code.  
      - If the number of unique subjects from the dataset matches the
        number of subjects to be simulated, sampling without replacement
        will be used (i.e. a 1:1 substitution). Otherwise, sampling
        *with* replacement will be used.  
      - Don’t forget to set the corresponding OMEGAs to 0 if you are
        sampling EBEs from the dataset (see ‘Assessing Variability’
        section below).  
      - Tip: you may use the “Data Input” page’s code editor to rename
        columns if required.  
    - When the simulations are generated, a popup dialog box will appear
      on the lower right hand corner to notify the user the list of
      covariates which found a match in the model code (thus are
      replaced accordingly).

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/egfrexample2.png)

#### Assessing Variability

Both OMEGAs and SIGMAs, if it exists in the model, will be available for
the user to adjust on the bottom left hand side of the page. Once ready,
click the “Update Model” button to generate new simulations.  
- There are built-in checks to ensure matrices are positive
semi-definite and non-negative, however the user should make sure that
values are sensible. The “Matrix Info” box below should match the
matrices - if not, that means the inputted matrices were invalid and the
matrices has reverted to its last known state.

1.  A plot with variability should appear on the right after “Update
    Model” has been pressed (note: any time the matrices are changed,
    the user needs to click the “Update Model” for it to take effect).  
2.  The display can be changed to either show percentile range or
    individual profiles in the “Plotting Options”.  
3.  Percentage of subjects above a certain value can be calculated in
    the “Threshold Calculations” box on the right.
    - By default, the last time is used. However this can be changed
      using the “At Time (Original Scale)” option.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/varplot.png)

#### Comparing Exposure Differences

Summary of exposure metrics are readily available to be viewed, which is
handy when assessing differences in models, dosing regimens, and/or
demographics. 

1.  Navigate to the “Exposure Box Plots” on the top right side of the
    page.  
2.  Select the time intervals of interest to derive metrics, which could
    be relevant when deriving AUCtau,ss, for example. By default the
    entire time range is used.
3.  Pick an exposure metric in the “Select Metric” option in the
    “Plotting Options” box. Currently, AUC, Cmax, Cmin, Cavg, Clast,
    Tmax, and Tmin are supported.
4.  Labels, titles, and the option to insert more summary statistics are
    available to further customize the plot, allowing great
    “off-the-shelf” graphics to be downloaded for presentations.

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/expplot.png)

#### Saving and Restoring Sessions

The current model and settings can be saved as a .rds file to be stored
locally, and re-loaded at any time for convenience, which includes
support of any uploaded datasets and filtering options. The buttons are
located below the main code editor. Loading a session restores and runs
its model code and data-filtering code automatically, so only load
session files from sources you trust.

#### Reproducible Simulation Code

All relevant model information can be exported as a .zip bundle for
local execution to fully reproduce the simulations. A built-in R script
is also provided for ease of transfer into the user’s preferred
workflow, allowing it to be easily QC’d. 

![](https://raw.githubusercontent.com/stevechoy/MVPapp/master/man/figures/readme/session.png)

## Extended Features and Vignettes

### Using MVP with AI

AI assistants can run MVP for you from a plain-language request
(referring it as *MVP* and *MVPapp* both work):

> Use MVP to compare 200 mg once daily and 100 mg twice daily in 200
> adults. What percentage of patients stay above 0.5 mg/L at the trough?

> *(attach a paper)* Use MVP to translate the final model in this paper
> into mrgsolve code and give me the .cpp file.

> Use MVP to simulate the model from this paper with the dosing they
> studied: *(paste its DOI or link)*

The results come from MVP itself, with the assumptions the assistant
made listed for you. Setup is simple:

- **No R (an AI chat app with skills):** add the [MVPapp
  skill](https://github.com/stevechoy/MVPapp/raw/master/claude-plugin/mvpapp-skill.zip)
  once (in Claude: Customize \> Skills, or Plugins \> Add \> Upload
  plugin in newer versions); the assistant installs and runs MVP in its
  own workspace. Install the skill or the plugin, not both; to update,
  see “Updating to a new version” in [Using MVPapp with
  AI](https://stevechoy.github.io/MVPapp/articles/using-ai.html). The
  skill uses the open [Agent Skills](https://agentskills.io) format; it needs
  an app that can run code with internet access, and has been tested
  with Claude.

- **R on your computer:** an assistant that runs commands on your
  computer (e.g. Claude Code or Codex) only needs the skill; in Claude
  Code, install the MVPapp plugin (marketplace `stevechoy/MVPapp`),
  which includes it. For Claude Desktop chats, install the optional
  packages (`install.packages(c("mcptools", "ellmer", "callr"))`), quit
  Claude Desktop fully, run
  `MVPapp::mvp_mcp_config(install = TRUE, test = TRUE)` (with MVPapp
  1.1.0, leave out `test = TRUE`) and open it again. Results can be
  opened in the app.

- **Other assistants that support MCP** (e.g. OpenAI Codex, Gemini CLI,
  Cursor): run `MVPapp::mvp_mcp_server()`; `MVPapp::mvp_mcp_config()`
  prints the settings. This needs the optional packages mcptools and
  ellmer.

- **No install usage (prompt-only):** in an AI chat that can run code
  with internet access, you can also start a conversation by pasting
  this paragraph before your request:

  ``` text
  Use MVP (the MVPapp R package) for this. First set it up: run "git clone --depth 1 https://github.com/stevechoy/MVPapp",
  then "bash MVPapp/claude-plugin/skills/mvpapp/scripts/install_mvpapp.sh", and read
  MVPapp/claude-plugin/skills/mvpapp/SKILL.md and the reference files it points to, and follow them.
  ```

  Or name the GitHub repository in your request (“Use MVPapp from
  github.com/stevechoy/MVPapp to …”): the assistant then finds these
  instructions in the repository itself. A link to the MVPapp website or
  the name alone is not enough.

See the article on [Using MVPapp with
AI](https://stevechoy.github.io/MVPapp/articles/using-ai.html)
(`vignette("using-ai", package = "MVPapp")`) for setup details and many
more example requests.

### Scripting MVPapp

See the article on [Scripting
MVPapp](https://stevechoy.github.io/MVPapp/articles/scripting.html)
(`vignette("scripting", package = "MVPapp")`) to use the main features
of MVP from R without the app.

### AI model translation

Please see the article on [Automatic Model
Translation](https://stevechoy.github.io/MVPapp/articles/automatic-translation.html),
or access the vignette on this topic in R
(`vignette("automatic-translation", package = "MVPapp")`) for a short
guide on how to set up MVP to use generative AI models to translate any
document into mrgsolve, rxode2, or NONMEM code. Without an API key, you
can instead ask an AI assistant to translate a model with MVP’s own
instructions and return a compiled `.cpp` file (see [Using MVP with
AI](#using-mvp-with-ai)).

### Providing external models and changing default settings

Please see the article on [Supplying Passworded
Models](https://stevechoy.github.io/MVPapp/articles/supply-passwords.html),
or access the vignette on this topic in R
(`vignette("supply-passwords", package = "MVPapp")`) for instructions on
how to provide external models on App start-up.

### Effective Exploratory Data Analysis (EDA)

Please see the article on [Effective Exploratory Data Analysis
(EDA)](https://stevechoy.github.io/MVPapp/articles/data-exploration.html),
or access the vignette on this topic in R
(`vignette("data-exploration", package = "MVPapp")`) for a short guide
on using MVP to perform quick EDA.

### Deploy MVP (e.g. Posit Connect, shinyapps.io)

`mvp_app()` takes the same arguments as `run_mvp()` but returns the app
instead of launching it. To deploy MVP, install `MVPapp` and use an
`app.R` file containing a single line, for example:

``` r
MVPapp::mvp_app(authentication_code = "some_password")
```

The deployment then records the installed `MVPapp` version like any
other package dependency. The AI assistant routes (see [Using MVP with
AI](#using-mvp-with-ai)) run MVP in the assistant’s workspace or on the
user’s computer, not in a deployed app.

### Company branding

For a company deployment, the title, colour, logo and favicon can be set
at launch without editing any package files. All arguments are optional;
the default (`NULL`) keeps the standard look.

``` r
MVPapp::mvp_app(
  brand_color   = "#F36633",                 # navbar, active tab, panel and table headers, spinners
  brand_logo    = "path/to/company_logo.png", # shown in the navbar in front of the title
  brand_favicon = "path/to/favicon.png",      # browser tab icon
  page_title    = "Company Model Visualization Platform"
)
```

Image files are read from where they are (they do not need to be inside
the package) and a web URL also works. White or black text is chosen
automatically for readability on `brand_color`; use `brand_text_color`
to override it.

### Sources for patient databases

The raw data and code used for deriving the populations used in MVP for
the NHANES, CDC, and WHO databases are available inside the `data-raw`
folder on Github (note: not included as part of the R-package).

## Related Publication

The design aspects of MVP are further discussed in this [publication in
CPT:PSP](https://ascpt.onlinelibrary.wiley.com/doi/10.1002/psp4.70023),
which you may use for citation purposes.
