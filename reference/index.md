# Package index

## Launch the app

- [`mvp_app()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  [`run_mvp()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  : Launch Model Visualization Platform App

## Models

Built-in templates, compiling a model and what it contains.

- [`mvp_templates()`](https://stevechoy.github.io/MVPapp/reference/mvp_templates.md)
  : Built-in model templates
- [`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md)
  : Compile a model
- [`mvp_params()`](https://stevechoy.github.io/MVPapp/reference/mvp_params.md)
  : Parameters, outputs and variability of a model

## Your own models (NONMEM and AI translation)

- [`mvp_translate()`](https://stevechoy.github.io/MVPapp/reference/mvp_translate.md)
  : Translate a model to mrgsolve with an AI model
- [`mvp_fetch_paper()`](https://stevechoy.github.io/MVPapp/reference/mvp_fetch_paper.md)
  : Get a model from a publication
- [`mvp_translation_prompt()`](https://stevechoy.github.io/MVPapp/reference/mvp_translation_prompt.md)
  : Prompts for translating a model to mrgsolve with an AI model
- [`mvp_nonmem_estimates()`](https://stevechoy.github.io/MVPapp/reference/mvp_nonmem_estimates.md)
  : Final parameter estimates of a NONMEM run

## Dosing, sampling and populations

- [`mvp_dose()`](https://stevechoy.github.io/MVPapp/reference/mvp_dose.md)
  : A dosing regimen
- [`mvp_times()`](https://stevechoy.github.io/MVPapp/reference/mvp_times.md)
  : Sampling times
- [`mvp_population()`](https://stevechoy.github.io/MVPapp/reference/mvp_population.md)
  : A virtual population
- [`mvp_covariate()`](https://stevechoy.github.io/MVPapp/reference/mvp_covariate.md)
  : A covariate distribution
- [`mvp_population_summary()`](https://stevechoy.github.io/MVPapp/reference/mvp_population_summary.md)
  [`mvp_population_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_population_summary.md)
  : Summary and plots of a virtual population

## Simulation and sensitivity analysis

The Simulation, Variability and Parameter Sensitivity pages from R code.

- [`mvp_simulate()`](https://stevechoy.github.io/MVPapp/reference/mvp_simulate.md)
  : Simulate a model
- [`mvp_dose_options()`](https://stevechoy.github.io/MVPapp/reference/mvp_dose_options.md)
  : Dosing options
- [`mvp_sensitivity()`](https://stevechoy.github.io/MVPapp/reference/mvp_sensitivity.md)
  : Single-parameter sensitivity analysis
- [`mvp_batch()`](https://stevechoy.github.io/MVPapp/reference/mvp_batch.md)
  : Batch sensitivity runs (tornado and spider plots)
- [`mvp_exposures()`](https://stevechoy.github.io/MVPapp/reference/mvp_exposures.md)
  : Exposure metrics
- [`mvp_compare()`](https://stevechoy.github.io/MVPapp/reference/mvp_compare.md)
  : Compare simulations
- [`mvp_target()`](https://stevechoy.github.io/MVPapp/reference/mvp_target.md)
  : Target attainment
- [`mvp_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_plot.md)
  : Plot a simulation
- [`mvp_observed()`](https://stevechoy.github.io/MVPapp/reference/mvp_observed.md)
  : Observed data to overlay on simulation plots
- [`mvp_bundle()`](https://stevechoy.github.io/MVPapp/reference/mvp_bundle.md)
  : Reproducible bundle

## Data exploration and NCA

- [`mvp_data()`](https://stevechoy.github.io/MVPapp/reference/mvp_data.md)
  : Prepare a dataset as the app's Data Input page
- [`mvp_data_summary()`](https://stevechoy.github.io/MVPapp/reference/mvp_data_summary.md)
  : Summary statistics of a dataset
- [`mvp_data_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_data_plot.md)
  : General plot of a dataset
- [`mvp_ind_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_ind_plot.md)
  : Individual plots of a dataset
- [`mvp_corr_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_corr_plot.md)
  [`mvp_hist_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_corr_plot.md)
  : Correlation and histogram plots of a dataset
- [`mvp_nca()`](https://stevechoy.github.io/MVPapp/reference/mvp_nca.md)
  : Non-compartmental analysis of a dataset

## Back to the app

- [`mvp_open_in_app()`](https://stevechoy.github.io/MVPapp/reference/mvp_open_in_app.md)
  [`mvp_save_session()`](https://stevechoy.github.io/MVPapp/reference/mvp_open_in_app.md)
  : Open a simulation in the app

## AI assistants (MCP)

Tools for AI assistants such as Claude; see vignette(“using-ai”).

- [`mvp_mcp_tools()`](https://stevechoy.github.io/MVPapp/reference/mvp_mcp_tools.md)
  [`mvp_mcp_server()`](https://stevechoy.github.io/MVPapp/reference/mvp_mcp_tools.md)
  : MVPapp tools for AI assistants (MCP)
- [`mvp_mcp_config()`](https://stevechoy.github.io/MVPapp/reference/mvp_mcp_config.md)
  : Set up MVPapp's MCP server in Claude

## Virtual patient databases

- [`nhanes.filtered`](https://stevechoy.github.io/MVPapp/reference/nhanes.filtered.md)
  : NHANES population (1999-2023)
- [`cdc.expand`](https://stevechoy.github.io/MVPapp/reference/cdc.expand.md)
  : CDC pediatric virtual population
- [`who.expand`](https://stevechoy.github.io/MVPapp/reference/who.expand.md)
  : WHO pediatric virtual population

## Internal

- [`` `%>%` ``](https://stevechoy.github.io/MVPapp/reference/pipe.md) :
  Pipe operator
