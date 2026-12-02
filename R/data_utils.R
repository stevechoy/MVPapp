# Dataset helpers

#-------------------------------------------------------------------------------
#' @name check_and_combine_df
#'
#' @title combined 2 datasets for download
#' @param model_1_is_valid  logical TRUE/FALSE
#' @param model_2_is_valid  logical TRUE/FALSE
#' @param input_df_1        Model 1 simulated data
#' @param input_df_2        Model 2 simulated data
#'
#' @returns a df
#' @importFrom dplyr intersect full_join
#' @noRd
#-------------------------------------------------------------------------------

check_and_combine_df <- function(model_1_is_valid,
                                 model_2_is_valid,
                                 input_df_1 = NULL,
                                 input_df_2 = NULL) {

  if(model_1_is_valid & model_2_is_valid) {

    common_columns <- dplyr::intersect(names(input_df_1), names(input_df_2))
    combined_model <- dplyr::full_join(input_df_1, input_df_2, by = common_columns)

    return(combined_model)

  } else if (model_1_is_valid) {
    return(input_df_1)
  } else if (model_2_is_valid) {
    return(input_df_2)
  } else {stop('There are no valid datasets to be downloaded.')}
}

#-------------------------------------------------------------------------------
#' @name search_id_col
#' @title Search for Likely ID Columns
#'
#' @description
#' Searches through several common column names that could be used to create the
#' "ID" column in the dataset, and push that to the first column of the dataset
#'
#' @param orig_df The dataframe used for searching
#' @param names_of_id_cols Likely column names, in order of search priority
#'
#' @returns a dataframe
#' @importFrom dplyr mutate select
#' @noRd
#-------------------------------------------------------------------------------

search_id_col <- function(orig_df,
                          names_of_id_cols = c("SUBJIDN", "SUBJID", "USUBJID", "PTNO")) {
  derive_column(orig_df, "ID", names_of_id_cols, first = TRUE)
}

#-------------------------------------------------------------------------------
#' @name search_time_col
#' @title Search for Likely TIME Columns
#'
#' @description
#' Searches through several common column names that could be used to create the
#' "TIME" column in the dataset
#'
#' @param orig_df The dataframe used for searching
#' @param names_of_time_cols Likely column names, in order of search priority
#'
#' @returns a dataframe
#' @importFrom dplyr mutate select
#' @noRd
#-------------------------------------------------------------------------------

search_time_col <- function(orig_df,
                            names_of_time_cols = c("TAFD", "TSFD", "ATFD", "ATSD")) {
  derive_column(orig_df, "TIME", names_of_time_cols)
}

#-------------------------------------------------------------------------------
#' @name derive_column
#'
#' @title Create a missing column from the first available alternative column
#'
#' @param df          dataset
#' @param target      column to create, e.g. "ID"
#' @param candidates  columns to copy it from, in order of preference
#' @param first       move the new column to the front
#'
#' @returns df, unchanged when `target` exists or no candidate is found
#' @noRd
#-------------------------------------------------------------------------------
derive_column <- function(df, target, candidates, first = FALSE) {
  source <- intersect(candidates, names(df))[1]
  if (target %in% names(df) || is.na(source)) return(df)

  df <- dplyr::mutate(df, !!target := .data[[source]])
  if (first) df <- dplyr::relocate(df, dplyr::all_of(target))
  safely_showNotification(paste0(target, " column has been created from '", source, "' column."),
                          type = "message", duration = 10)
  df
}

#-------------------------------------------------------------------------------
#' @name apply_data_options
#' @title The Data Input page's built-in dataset options
#'
#' @description
#' Applied to an uploaded dataset before the code editor, in this order:
#' column names to upper case and without "#"/"@" (duplicates renamed),
#' EVID and BLQ filters, CMT, ID and TIME columns created if missing, and
#' coercion to numeric. Shared by the app and mvp_data().
#'
#' @returns the dataset; attribute "renamed_duplicates" holds duplicated
#'   column names that were renamed (for a warning)
#' @noRd
#-------------------------------------------------------------------------------
apply_data_options <- function(tmp,
                               upper_names   = TRUE,
                               remove_pound  = TRUE,
                               evid_filter   = FALSE,
                               blq_filter    = TRUE,
                               create_cmt    = TRUE,
                               create_id     = TRUE,
                               create_time   = TRUE,
                               all_numeric   = FALSE) {
  # Rename on the plain names vector first: dplyr::rename_all() refuses to
  # create duplicate names (e.g. "dv" and "DV", or "#ID" and "ID"), so the
  # duplicate check has to run after these renames, not before.
  col_names <- names(tmp)
  if (upper_names)  col_names <- toupper(col_names)
  if (remove_pound) col_names <- gsub("[#@]", "", col_names)
  dups <- character(0)
  if (any(duplicated(col_names))) {
    dup_cols <- which(duplicated(col_names) | duplicated(col_names, fromLast = TRUE))
    dups <- unique(col_names[dup_cols])
    # The first occurrence keeps its name (so e.g. ID and DV still exist);
    # later ones get a suffix: DV, DV_1, ID, ID_1
    col_names <- make.unique(col_names, sep = "_")
  }
  names(tmp) <- col_names

  if (evid_filter && "EVID" %in% names(tmp)) tmp <- tmp %>% dplyr::filter(EVID < 1)
  if (blq_filter && "BLQ" %in% names(tmp))   tmp <- tmp %>% dplyr::filter(BLQ < 1)
  if (create_cmt && !("CMT" %in% names(tmp))) tmp <- tmp %>% dplyr::mutate(CMT = 2)
  if (create_id)   tmp <- search_id_col(tmp, names_of_id_cols = c("SUBJIDN", "SUBJID", "USUBJID", "PTNO"))
  if (create_time) tmp <- search_time_col(tmp, names_of_time_cols = c("TAFD", "TSFD", "ATFD", "ATSD"))
  if (all_numeric) tmp <- as.data.frame(lapply(tmp, function(x) as.numeric(as.character(x))))
  attr(tmp, "renamed_duplicates") <- dups
  tmp
}

#-------------------------------------------------------------------------------
#' @name add_cfb_columns
#' @title Change from baseline columns (DV_CFB, DV_CFBPCT)
#'
#' @description
#' The baseline is the first non-missing DV per ID and CMT among observation
#' rows (EVID == 0 when there is an EVID column, otherwise all rows).
#'
#' @returns the dataset with DV_CFB and DV_CFBPCT after DV; attribute "cfb"
#'   is "evid", "all", or "missing" (ID, CMT or DV absent: unchanged)
#' @noRd
#-------------------------------------------------------------------------------
add_cfb_columns <- function(nonmem_dataset) {
  if (!all(c("ID", "CMT", "DV") %in% names(nonmem_dataset))) {
    attr(nonmem_dataset, "cfb") <- "missing"
    return(nonmem_dataset)
  }
  dv <- suppressWarnings(as.numeric(nonmem_dataset$DV))   # handles "." -> NA

  # Use EVID == 0 only if the column exists; otherwise treat every row as eligible
  has_evid <- "EVID" %in% names(nonmem_dataset)
  obs <- if (has_evid) {
    !is.na(nonmem_dataset$EVID) & nonmem_dataset$EVID == 0
  } else {
    rep(TRUE, nrow(nonmem_dataset))
  }

  # Baseline per ID/CMT: first non-missing DV among eligible rows, fully vectorised
  key   <- paste(nonmem_dataset$ID, nonmem_dataset$CMT, sep = "\r")
  ok    <- obs & !is.na(dv)
  first <- which(ok)[!duplicated(key[ok])]    # row index of first eligible record per group
  bl    <- dv[first][match(key, key[first])]  # NA where a group has no eligible record

  nonmem_dataset$DV_CFB    <- ifelse(obs, dv - bl, NA_real_)
  nonmem_dataset$DV_CFBPCT <- ifelse(obs & !is.na(bl) & bl != 0,
                                     100 * (dv - bl) / bl, NA_real_)

  # Move DV_CFB and DV_CFBPCT directly after DV
  new_cols  <- c("DV_CFB", "DV_CFBPCT")
  other     <- setdiff(names(nonmem_dataset), new_cols)
  dv_pos    <- match("DV", other)
  new_order <- c(other[seq_len(dv_pos)], new_cols, other[-seq_len(dv_pos)])

  if (data.table::is.data.table(nonmem_dataset)) {
    data.table::setcolorder(nonmem_dataset, new_order)
  } else {
    nonmem_dataset <- nonmem_dataset[, new_order, drop = FALSE]
  }
  attr(nonmem_dataset, "cfb") <- if (has_evid) "evid" else "all"
  nonmem_dataset
}
