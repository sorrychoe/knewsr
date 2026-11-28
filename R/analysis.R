#' Count articles over time
#'
#' Counts articles per day, week (starting Monday) or month, optionally per
#' group such as `source`. Periods without articles get `n = 0`, so the
#' result can be plotted directly with [plot_volume()]. Articles without a
#' date are left out.
#'
#' @param news A tibble from [as_news()].
#' @param by Optional columns of `news` to count by, e.g. `"source"`.
#' @param unit `"day"`, `"week"` or `"month"`.
#'
#' @return A tibble with `date` (start of the period), the `by` columns and
#'   `n`.
#' @examples
#' news <- as_news(president_lee_2026_08)
#' count_articles(news, unit = "week")
#' count_articles(news, by = "source", unit = "week")
#' @export
count_articles <- function(news, by = NULL, unit = c("day", "week", "month")) {
  check_news(news)
  check_cols(news, by, "news")
  unit <- rlang::arg_match(unit)
  period <- floor_date(news$date, unit)
  if (all(is.na(period))) rlang::abort("`news` has no dates.")

  d <- news[!is.na(period), by, drop = FALSE]
  d$date <- period[!is.na(period)]
  counts <- dplyr::count(d, dplyr::across(dplyr::all_of(c("date", by))))

  periods <- seq_periods(min(d$date), max(d$date), unit)
  groups <- unique(d[, by, drop = FALSE])
  grid <- if (length(by)) {
    cross_rows(tibble::tibble(date = periods), groups)
  } else {
    tibble::tibble(date = periods)
  }
  out <- dplyr::left_join(grid, counts, by = c("date", by))
  out$n[is.na(out$n)] <- 0L
  out[do.call(order, unname(as.list(out[c(by, "date")]))), , drop = FALSE]
}

seq_periods <- function(from, to, unit) {
  seq(from, to, by = switch(unit, day = "day", week = "week", month = "month"))
}

cross_rows <- function(a, b) {
  a[rep(seq_len(nrow(a)), each = nrow(b)), , drop = FALSE] |>
    dplyr::bind_cols(b[rep(seq_len(nrow(b)), times = nrow(a)), , drop = FALSE])
}

#' Keywords in context
#'
#' Finds every occurrence of a pattern in the articles and shows the
#' characters around it, to check how a term is used.
#'
#' @param news A tibble from [as_news()].
#' @param pattern Text to look for; a regular expression if `fixed = FALSE`.
#' @param field Column to search: `"text"` or `"title"`.
#' @param window Number of characters to show on each side.
#' @param fixed If `TRUE`, `pattern` is matched literally.
#'
#' @return A tibble with one row per match: `doc_id`, `pre`, `match` and
#'   `post`.
#' @examples
#' news <- as_news(president_lee_2026_08)
#' kwic_ko(news, "\uc608\uc0b0", field = "title", window = 10)
#' @export
kwic_ko <- function(news, pattern, field = c("text", "title"), window = 20, fixed = TRUE) {
  check_news(news)
  field <- rlang::arg_match(field)
  stopifnot(is.character(pattern), length(pattern) == 1, nzchar(pattern))
  stopifnot(is.numeric(window), length(window) == 1, window >= 0)
  x <- news[[field]]
  x[is.na(x)] <- ""
  m <- gregexpr(pattern, x, fixed = fixed, perl = !fixed)
  hit <- vapply(m, function(g) g[1] > 0, logical(1))
  rows <- lapply(which(hit), function(i) {
    start <- as.integer(m[[i]])
    len <- attr(m[[i]], "match.length")
    tibble::tibble(
      doc_id = news$doc_id[i],
      pre = substring(x[i], pmax(1, start - window), start - 1),
      match = substring(x[i], start, start + len - 1),
      post = substring(x[i], start + len, start + len - 1 + window)
    )
  })
  if (!length(rows)) {
    return(tibble::tibble(doc_id = character(), pre = character(),
                          match = character(), post = character()))
  }
  dplyr::bind_rows(rows)
}

#' Remove near-duplicate articles
#'
#' Groups articles whose title or text is nearly the same, such as wire
#' stories republished by several outlets or revised versions of one
#' article, and keeps the first article of each group. Similarity is the
#' Jaccard index of character n-grams (spaces ignored).
#'
#' @param news A tibble from [as_news()].
#' @param field Column to compare: `"title"` or `"text"`.
#' @param threshold Minimum Jaccard similarity (0 to 1) for two articles to
#'   count as duplicates.
#' @param n Length of the character n-grams.
#' @param action `"drop"` keeps the first article of each group; `"mark"`
#'   keeps all articles and adds a `dup_group` column (the `doc_id` of the
#'   group's first article).
#'
#' @return `news` without the duplicates, or with a `dup_group` column.
#' @examples
#' news <- as_news(data.frame(
#'   title = c("\uc815\ubd80, \ub0b4\ub144 \uc608\uc0b0\uc548 \ubc1c\ud45c",
#'             "[\uc18d\ubcf4] \uc815\ubd80, \ub0b4\ub144 \uc608\uc0b0\uc548 \ubc1c\ud45c",
#'             "\uad6d\ud68c \ubcf8\ud68c\uc758 \uac1c\ud68c"),
#'   text = "", date = "2024-01-02", source = c("A", "B", "C")
#' ))
#' dedup_similar(news, threshold = 0.6, action = "mark")[, c("title", "dup_group")]
#' @export
dedup_similar <- function(news, field = c("title", "text"), threshold = 0.8, n = 2,
                          action = c("drop", "mark")) {
  check_news(news)
  field <- rlang::arg_match(field)
  action <- rlang::arg_match(action)
  stopifnot(is.numeric(threshold), length(threshold) == 1, threshold > 0, threshold <= 1)
  stopifnot(is.numeric(n), length(n) == 1, n >= 1)

  x <- gsub("[[:space:]]+", "", news[[field]])
  x[is.na(x)] <- ""
  shingles <- lapply(x, function(s) {
    if (!nzchar(s)) return(character())
    if (nchar(s) <= n) return(s)
    unique(substring(s, 1:(nchar(s) - n + 1), n:nchar(s)))
  })
  group <- seq_along(x)
  if (length(x) > 1 && sum(lengths(shingles))) {
    vocab <- unique(unlist(shingles))
    m <- Matrix::sparseMatrix(i = rep(seq_along(x), lengths(shingles)),
                              j = match(unlist(shingles), vocab), x = 1,
                              dims = c(length(x), length(vocab)))
    inter <- Matrix::summary(Matrix::tcrossprod(m))
    inter <- inter[inter$i < inter$j, , drop = FALSE]
    size <- lengths(shingles)
    jac <- inter$x / (size[inter$i] + size[inter$j] - inter$x)
    edges <- inter[jac >= threshold, c("i", "j"), drop = FALSE]
    # Connected components: propagate the smallest row index along the edges.
    repeat {
      new <- group
      new[edges$j] <- pmin(new[edges$j], new[edges$i])
      new[edges$i] <- pmin(new[edges$i], new[edges$j])
      new <- new[new]
      if (identical(new, group)) break
      group <- new
    }
  }
  if (action == "mark") {
    news$dup_group <- news$doc_id[group]
    return(news)
  }
  news[group == seq_along(group), , drop = FALSE]
}

#' Count dictionary categories
#'
#' Counts tokens that belong to user-defined categories, such as issue or
#' frame dictionaries, in total, per document or per group.
#'
#' @param tokens Output of [tokenize_ko()].
#' @param dict A named list of character vectors: one element per category,
#'   holding its terms. A term may belong to several categories.
#' @param by Optional columns of `tokens` to count by, e.g. `"doc_id"` or
#'   `"source"`.
#'
#' @return A tibble with the `by` columns, `category`, `n` (matching tokens)
#'   and `n_docs` (documents with at least one match). Categories without
#'   matches get `n = 0`.
#' @examples
#' tokens <- tokenize_ko(as_news(president_lee_2026_08), keep = "source")
#' dict <- list(
#'   economy = c("\uacbd\uc81c", "\uc608\uc0b0", "\uae08\ub9ac"),
#'   diplomacy = c("\uc678\uad50", "\ud55c\ubbf8", "\uc815\uc0c1\ud68c\ub2f4")
#' )
#' count_dictionary(tokens, dict, by = "source")
#' @export
count_dictionary <- function(tokens, dict, by = NULL) {
  check_tokens(tokens, by)
  if (!is.list(dict) || is.null(names(dict)) || any(!nzchar(names(dict))) ||
      !all(vapply(dict, is.character, logical(1)))) {
    rlang::abort("`dict` must be a named list of character vectors.")
  }
  map <- tibble::tibble(category = rep(names(dict), lengths(dict)),
                        token = unlist(dict, use.names = FALSE))
  hits <- dplyr::inner_join(tokens[, unique(c("doc_id", by, "token")), drop = FALSE],
                            map, by = "token", relationship = "many-to-many")
  counts <- hits |>
    dplyr::summarise(n = dplyr::n(), n_docs = dplyr::n_distinct(.data$doc_id),
                     .by = dplyr::all_of(c(by, "category")))

  grid <- tibble::tibble(category = names(dict))
  if (length(by)) grid <- cross_rows(unique(tokens[, by, drop = FALSE]), grid)
  out <- dplyr::left_join(grid, counts, by = c(by, "category"))
  out$n[is.na(out$n)] <- 0L
  out$n_docs[is.na(out$n_docs)] <- 0L
  out
}
