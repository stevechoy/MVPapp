# Built-in model templates

The model templates of the app's "Select Model" list, by id. Pass an id
to
[`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md).

## Usage

``` r
mvp_templates()
```

## Value

A data frame with columns `id`, `name` (as in the app) and `description`
(the template's `$PROB` line).

## See also

[`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md),
[`mvp_params()`](https://stevechoy.github.io/MVPapp/reference/mvp_params.md)

## Examples

``` r
mvp_templates()
#>                      id                                                name
#> 1                  1cmt                                    1 Compartment PK
#> 2              1cmt_lag                      1 Compartment PK with Lag time
#> 3              1cmt_abs        1 Compartment PK with Absorption Compartment
#> 4          1cmt_transit               1 Compartment PK (Transit Absorption)
#> 5                  2cmt                                    2 Compartment PK
#> 6              2cmt_abs        2 Compartment PK with Absorption Compartment
#> 7               2cmt_mm                 2 Compartment PK (Michaelis-Menten)
#> 8             2cmt_tmdd 2 Compartment PK (Target Mediated Drug Disposition)
#> 9          2cmt_qe_tmdd           2 Compartment PK (Quasi Equilibrium TMDD)
#> 10         2cmt_mm_tmdd            2 Compartment PK (Michaelis-Menten TMDD)
#> 11        pkpd_indirect               2 Compartment PK/PD (Indirect Effect)
#> 12               pk_tgi                    PK Tumor Growth Inhibition Model
#> 13              kpd_tgi                   KPD Tumor Growth Inhibition Model
#> 14         tte_gompertz                      Time To Event Model (Gompertz)
#> 15          tte_weibull                       Time To Event Model (Weibull)
#> 16      tte_loglogistic                  Time To Event Model (Log-logistic)
#> 17   pkpd_adaptive_dose                   PKPD with Adaptive Dosing Regimen
#> 18 pk_adaptive_interval                    PK with Adaptive Dosing Interval
#> 19      pk_parallel_abs    PK with Parallel Zero and First-order Absorption
#> 20    pk_sequential_abs  PK with Sequential Zero and First-order Absorption
#> 21                blank                                      Blank Template
#>                                                                              description
#> 1                                  1 Compartment model w/ Weight effect on PK parameters
#> 2      1 Compartment model + Absorption CMT w/ Weight effect on PK parameters (Lag time)
#> 3                 1 Compartment model + Absorption CMT w/ Weight effect on PK parameters
#> 4                                            1 Compartment model with Transit Absorption
#> 5                                  2 Compartment model w/ Weight effect on PK parameters
#> 6                 2 Compartment model + Absorption CMT w/ Weight effect on PK parameters
#> 7                                  2 Compartment model with Michaelis-Menten elimination
#> 8                       2 Compartment model with Target Mediated Drug Disposition (TMDD)
#> 9      2 Compartment model with Quasi-equilibrium / rapid binding (QE/RB) model for TMDD
#> 10                      2 Compartment model with Michaelis-Menten approximation for TMDD
#> 11                2 Compartment model + Absorption CMT w/ Weight effect on PK parameters
#> 12                                                      PK Tumor Growth Inhibition Model
#> 13                         KPD tumor growth inhibition model w/ gompertz and effect cmt.
#> 14                                                        Time To Event model (Gompertz)
#> 15                                                         Time To Event model (Weibull)
#> 16                                                    Time To Event model (Log-logistic)
#> 17 Adaptive dosing example using evtools plugin (mrgsolve v1.4.1 example, evtools-4.mod)
#> 18 Adaptive dosing example using evtools plugin (mrgsolve v1.4.1 example, evtools-5.mod)
#> 19                               Parallel zero and first-order absorption 2-cmt PK model
#> 20                             Sequential zero and first-order absorption 2-cmt PK model
#> 21                                                        Template (1 Compartment model)
```
