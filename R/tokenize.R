#' Tokenize Korean news
#'
#' Turns a news tibble into a long token table with one row per token.
#'
#' With `field = "keyword"` (the default) the comma-separated `keyword`
#' column (e.g. the keyword lists of BigKinds exports) is split, which is fast
#' and needs no morphological analyser. With `field = "text"` or `"title"`
#' the text is analysed by the morphological analyser chosen with `engine`:
#'
#' * `"mecab"`: MeCab-ko through \pkg{RcppMeCab}. Needs a system MeCab
#'   installation and the mecab-ko-dic dictionary.
#' * `"kiwi"`: Kiwi through \pkg{elbird}, which needs no system installation
#'   but a one-time model download with `elbird::get_model()`. elbird is not
#'   on CRAN; install it with
#'   `install.packages("elbird", repos = "https://mrchypark.r-universe.dev")`.
#'
#' The two analysers can split the same sentence differently, so use one
#' engine for a whole analysis. Choose it per call or once per session with
#' `options(knewsr.engine = "kiwi")`; the default is `"mecab"`.
#'
#' @param news A tibble from [as_news()].
#' @param field Column to tokenize: `"keyword"`, `"text"` or `"title"`.
#' @param pos Part-of-speech tags to keep when analysing text. `"noun"` keeps
#'   common and proper nouns (`NNG`, `NNP`); otherwise a vector of Sejong tags
#'   such as `c("NNG", "NNP", "VV")`. Ignored for `field = "keyword"`.
#' @param stopwords Tokens to drop.
#' @param min_nchar Drop tokens shorter than this many characters.
#' @param keep Columns of `news` (e.g. `"source"`, `"date"`) to carry over to
#'   the token table, for grouped counts and [keyness()].
#' @param engine Morphological analyser for `field = "text"` or `"title"`:
#'   `"mecab"` or `"kiwi"`.
#' @param dic Path to the mecab-ko-dic system dictionary, passed to
#'   [RcppMeCab::pos()] as `sys_dic`. `""` uses the MeCab default. Set it once
#'   with `options(knewsr.mecab_dic = "...")`. Only used by `engine = "mecab"`.
#'
#' @return A tibble with `doc_id`, the `keep` columns and `token`, in text
#'   order. Its `"engine"` attribute records how it was made: `"keyword"`,
#'   `"mecab"` or `"kiwi"`.
#' @examples
#' news <- as_news(president_lee_2026_08)
#' tokenize_ko(news, keep = "source")
#'
#' \donttest{
#' # MeCab-ko: needs MeCab-ko and mecab-ko-dic on the system (via 'RcppMeCab')
#' if (requireNamespace("RcppMeCab", quietly = TRUE)) {
#'   toks <- try(tokenize_ko(news, field = "title", engine = "mecab"), silent = TRUE)
#'   if (!inherits(toks, "try-error")) toks
#' }
#' # Kiwi: needs 'elbird' and its model (elbird::get_model())
#' if (requireNamespace("elbird", quietly = TRUE)) {
#'   toks <- try(tokenize_ko(news, field = "title", engine = "kiwi"), silent = TRUE)
#'   if (!inherits(toks, "try-error")) toks
#' }
#' }
#' @export
tokenize_ko <- function(news,
                        field = c("keyword", "text", "title"),
                        pos = "noun",
                        stopwords = stopwords_ko(),
                        min_nchar = 2,
                        keep = NULL,
                        engine = getOption("knewsr.engine", "mecab"),
                        dic = getOption("knewsr.mecab_dic", "")) {
  check_news(news)
  field <- rlang::arg_match(field)
  engine <- rlang::arg_match0(engine, c("mecab", "kiwi"))
  stopifnot(is.character(pos), is.numeric(min_nchar), length(min_nchar) == 1)
  missing_keep <- setdiff(keep, names(news))
  if (length(missing_keep)) {
    rlang::abort(paste0("Unknown `keep` column(s): ", paste(missing_keep, collapse = ", ")))
  }

  x <- news[[field]]
  x[is.na(x)] <- ""
  if (field == "keyword") {
    toks <- lapply(strsplit(x, ",", fixed = TRUE), trimws)
    engine <- "keyword"
  } else {
    tags <- if (identical(pos, "noun")) c("NNG", "NNP") else pos
    tagged <- if (engine == "mecab") analyse_mecab(x, dic) else analyse_kiwi(x)
    # MeCab joins compound tags ("NNG+JKS"), Kiwi marks irregular forms ("VV-I").
    toks <- lapply(tagged, function(t) unname(t[sub("[+-].*", "", names(t)) %in% tags]))
  }

  lens <- lengths(toks)
  out <- news[rep(seq_len(nrow(news)), lens), c("doc_id", keep), drop = FALSE]
  out$token <- as.character(unlist(toks, use.names = FALSE))
  out <- out[nchar(out$token) >= min_nchar & !out$token %in% stopwords, , drop = FALSE]
  attr(out, "engine") <- engine
  out
}

# Each analyser returns, per document, a character vector of tokens named by
# their part-of-speech tag.
analyse_mecab <- function(x, dic) {
  rlang::check_installed("RcppMeCab", reason = "to analyse Korean text with MeCab-ko.",
                         action = function(...) rlang::abort(c(
                           "The MeCab-ko engine needs the RcppMeCab package and a system MeCab-ko.",
                           i = "Install them, or use `engine = \"kiwi\"` instead."
                         )))
  res <- RcppMeCab::pos(x, join = FALSE, sys_dic = dic)
  if (!is.list(res)) res <- list(res) # a single document comes back unlisted
  res
}

analyse_kiwi <- function(x) {
  if (!requireNamespace("elbird", quietly = TRUE)) {
    rlang::abort(c(
      "The Kiwi engine needs the elbird package, which is not on CRAN.",
      i = 'Install it with `install.packages("elbird", repos = "https://mrchypark.r-universe.dev")`,',
      i = 'or use `engine = "mecab"` instead.'
    ))
  }
  if (!elbird::model_exists()) {
    rlang::abort(c("The Kiwi model is not installed.",
                   i = "Download it once with `elbird::get_model()`."))
  }
  res <- elbird::tokenize_tbl(x, stopwords = FALSE)
  doc <- factor(as.integer(res$sent), levels = seq_along(x))
  lapply(split(stats::setNames(res$form, res$tag), doc), identity)
}

#' Korean n-grams
#'
#' Builds n-grams from consecutive tokens of each document, after
#' [tokenize_ko()] has filtered parts of speech and stopwords.
#'
#' @inheritParams tokenize_ko
#' @param n Number of tokens per n-gram.
#' @param sep Separator between the tokens of an n-gram.
#' @param ... Passed on to [tokenize_ko()].
#'
#' @return A tibble with `doc_id`, the `keep` columns and `token`, where
#'   `token` holds the n-gram, so it works with every counting function.
#' @examples
#' news <- as_news(president_lee_2026_08)
#' ngrams_ko(news, n = 2, field = "keyword")
#' @export
ngrams_ko <- function(news, n = 2, sep = " ", ...) {
  stopifnot(is.numeric(n), length(n) == 1, n >= 1)
  toks <- tokenize_ko(news, ...)
  grams <- toks |>
    dplyr::mutate(
      token = do.call(paste, c(lapply(seq_len(n) - 1, function(k) dplyr::lead(.data$token, k)),
                               sep = sep)),
      .last = dplyr::lead(.data$doc_id, n - 1) == .data$doc_id
    )
  grams <- grams[!is.na(grams$.last) & grams$.last, , drop = FALSE]
  grams$.last <- NULL
  grams
}
