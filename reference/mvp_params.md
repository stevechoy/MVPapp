# Parameters, outputs and variability of a model

What an
[`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md)
contains: parameter names, values and descriptions, compartments,
captured outputs, and the OMEGA and SIGMA matrices.

## Usage

``` r
mvp_params(model)
```

## Arguments

- model:

  A model from
  [`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md)
  (or an mrgsolve model).

## Value

A list with `parameters` (data frame: `name`, `value`, `description`,
`unit`), `compartments` (data frame: `number`, `name`, `description`),
`outputs` (names that can be plotted: captured variables and
compartments), `omega` and `sigma` (matrices, labelled when the model
labels them).

## See also

[`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md)

## Examples

``` r
# \donttest{
if (interactive()) mvp_params(mvp_model("1cmt"))
# }
```
