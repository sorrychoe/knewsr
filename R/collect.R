#' Collect news from the Naver News Search API
#'
#' Searches Naver News through the official Open API and returns the results
#' in the standard news schema. The API returns headlines, a short summary
#' (`text`), the publication time and links, but not full article bodies.
#' `source` is the domain of the original article link.
#'
#' Register an application at <https://developers.naver.com/main/> to get a client
#' id and secret, and store them as the environment variables
#' `NAVER_CLIENT_ID` and `NAVER_CLIENT_SECRET` (e.g. in `.Renviron`) rather
#' than in scripts. The API returns at most 1,000 results per query and
#' allows 25,000 calls per day.
#'
#' With `content = TRUE`, the headline and full body of every result hosted
#' on Naver News (`n.news.naver.com` links) are read from the article page
#' with the \pkg{N2H4} package; other results keep the API headline and
#' summary. This reads Naver's web pages rather than the API: Naver's
#' robots.txt disallows automated access to them, so check Naver's terms of
#' use before collecting, keep volumes small and keep the `delay`.
#'
#' @param query Search query.
#' @param n Number of articles to collect (at most 1,000).
#' @param sort `"date"` for newest first, `"sim"` for relevance.
#' @param client_id,client_secret Naver Open API credentials.
#' @param content If `TRUE`, replace the headline and summary of Naver News
#'   results by the article's headline and body (needs \pkg{N2H4}).
#' @param delay Seconds to wait between article pages when `content = TRUE`.
#'
#' @return A tibble in the standard news schema with the extra columns
#'   `query`, `originallink` and `link`.
#' @examples
#' \donttest{
#' # needs Naver Open API credentials in NAVER_CLIENT_ID / NAVER_CLIENT_SECRET
#' if (nzchar(Sys.getenv("NAVER_CLIENT_ID"))) {
#'   news <- collect_naver("\uae30\uc900\uae08\ub9ac", n = 100)
#'   # headline and body of Naver News articles (needs 'N2H4')
#'   if (requireNamespace("N2H4", quietly = TRUE)) {
#'     news <- collect_naver("\uae30\uc900\uae08\ub9ac", n = 5, content = TRUE)
#'   }
#'   news
#' }
#' }
#' @export
collect_naver <- function(query, n = 100, sort = c("date", "sim"),
                          client_id = Sys.getenv("NAVER_CLIENT_ID"),
                          client_secret = Sys.getenv("NAVER_CLIENT_SECRET"),
                          content = FALSE, delay = 1) {
  rlang::check_installed("httr2", reason = "to call the Naver API.")
  stopifnot(is.logical(content), length(content) == 1, !is.na(content))
  stopifnot(is.numeric(delay), length(delay) == 1, delay >= 0)
  if (content) rlang::check_installed("N2H4", reason = "to read Naver News article pages.")
  stopifnot(is.character(query), length(query) == 1, nzchar(query))
  stopifnot(is.numeric(n), length(n) == 1, n >= 1)
  sort <- rlang::arg_match(sort)
  if (!nzchar(client_id) || !nzchar(client_secret)) {
    rlang::abort(c(
      "Naver API credentials are missing.",
      i = "Set NAVER_CLIENT_ID and NAVER_CLIENT_SECRET, e.g. with `usethis::edit_r_environ()`."
    ))
  }
  n <- min(n, 1000)

  pages <- list()
  for (start in seq(1, n, by = 100)) {
    display <- min(100, n - start + 1)
    resp <- httr2::request("https://openapi.naver.com/v1/search/news.json") |>
      httr2::req_url_query(query = query, display = display, start = start, sort = sort) |>
      httr2::req_headers(`X-Naver-Client-Id` = client_id,
                         `X-Naver-Client-Secret` = client_secret,
                         .redact = c("X-Naver-Client-Id", "X-Naver-Client-Secret")) |>
      httr2::req_error(body = function(resp) httr2::resp_body_json(resp)$errorMessage) |>
      httr2::req_retry(max_tries = 3) |>
      httr2::req_perform()
    items <- httr2::resp_body_json(resp, simplifyVector = TRUE)$items
    if (!is.data.frame(items) || !nrow(items)) break
    pages[[length(pages) + 1]] <- items
    if (nrow(items) < display) break
  }
  if (!length(pages)) {
    rlang::abort(paste0("No Naver News results for \"", query, "\"."))
  }

  items <- dplyr::bind_rows(pages)
  link <- ifelse(nzchar(items$originallink), items$originallink, items$link)
  df <- tibble::tibble(
    id = link,
    title = strip_html(items$title),
    text = strip_html(items$description),
    date = items$pubDate,
    source = url_domain(link),
    query = query,
    originallink = items$originallink,
    link = items$link
  )
  if (content) df <- add_naver_content(df, delay)
  as_news(df, id = "id", title = "title", text = "text", date = "date",
          source = "source", keyword = NA, dedup = TRUE, quiet = TRUE)
}

# Fill title and text of Naver News results from the article pages.
add_naver_content <- function(df, delay) {
  todo <- which(grepl("^https?://n\\.news\\.naver\\.com/", df$link))
  failed <- 0L
  for (k in seq_along(todo)) {
    i <- todo[k]
    if (k > 1 && delay > 0) Sys.sleep(delay)
    art <- tryCatch(naver_article(df$link[i]), error = function(e) NULL)
    if (is.null(art) || !nrow(art) || identical(art$body[1], "page is not news section.")) {
      failed <- failed + 1L
      next
    }
    if (!is.na(art$title[1]) && nzchar(art$title[1])) df$title[i] <- trimws(art$title[1])
    if (!is.na(art$body[1]) && nzchar(art$body[1])) df$text[i] <- trimws(art$body[1])
  }
  if (failed) {
    rlang::warn(paste0("Could not read ", failed, " of ", length(todo),
                       " Naver News article page(s); they keep the API headline and summary."))
  }
  df
}

# N2H4 renamed getContent() to news_content(); CRAN 0.8.4 only has getContent().
naver_article <- function(url) {
  ns <- asNamespace("N2H4")
  fn <- if (exists("news_content", envir = ns, inherits = FALSE)) ns$news_content else ns$getContent
  fn(url, col = c("title", "body"))
}

#' Collect news from RSS or Atom feeds
#'
#' Reads RSS 2.0 or Atom feeds, from URLs or local files, and returns their
#' items in the standard news schema. Feeds of the outlets in [rss_feeds()]
#' can be named by key with `outlet`; any other feed URL works as well.
#'
#' `text` is the full content (`content:encoded`) when the feed provides it,
#' otherwise the summary; HTML tags are removed and summaries that are only
#' an image become `NA`. `source` is the outlet name (see
#' [normalize_source()]) when the feed belongs to a known outlet, otherwise
#' the feed title. Tracking parameters (`utm_*`) are removed from links. A
#' warning is raised for feeds whose items carry no date (e.g. Hankyoreh).
#'
#' @param url One or more feed URLs or file paths.
#' @param outlet One or more outlet keys from [rss_feeds()], e.g. `"hani"`.
#'
#' @return A tibble in the standard news schema with the extra columns
#'   `feed` (the feed URL) and `link`. Items that appear in several feeds are
#'   kept once.
#' @examples
#' # a trimmed Yonhap News feed (titles and links only)
#' feed <- system.file("extdata", "sample_rss.xml", package = "knewsr")
#' collect_rss(feed)
#'
#' \donttest{
#' # reads live feeds, so needs an internet connection
#' if (requireNamespace("xml2", quietly = TRUE)) {
#'   news <- try(collect_rss(outlet = c("hani", "khan")), silent = TRUE)
#'   if (!inherits(news, "try-error")) news
#' }
#' }
#' @export
collect_rss <- function(url = NULL, outlet = NULL) {
  rlang::check_installed("xml2", reason = "to read RSS feeds.")
  if (is.null(url) && is.null(outlet)) rlang::abort("Give feed `url`s or `outlet` keys.")
  feeds <- rss_feeds()
  if (!is.null(outlet)) {
    stopifnot(is.character(outlet))
    bad <- setdiff(outlet, feeds$key)
    if (length(bad)) {
      rlang::abort(c(paste0("Unknown outlet key(s): ", paste(bad, collapse = ", "), "."),
                     i = paste0("Known keys: ", paste(feeds$key, collapse = ", "), ".")))
    }
  }
  if (!is.null(url)) stopifnot(is.character(url), length(url) >= 1)
  url <- c(url, feeds$rss[match(outlet, feeds$key)])
  items <- dplyr::bind_rows(lapply(url, read_feed))
  if (!nrow(items)) rlang::abort("The feed(s) contain no items.")
  as_news(items, id = "id", title = "title", text = "text", date = "date",
          source = "source", keyword = NA, dedup = TRUE, quiet = TRUE)
}

read_feed <- function(url) {
  doc <- xml2::read_xml(url)
  node <- function(x, names) {
    xp <- paste0("./*[", paste0("local-name()='", names, "'", collapse = " or "), "]")
    xml2::xml_find_first(x, xp)
  }
  first_text <- function(x, ...) {
    for (nm in c(...)) {
      v <- xml2::xml_text(node(x, nm))
      if (!is.na(v) && nzchar(trimws(v))) return(v)
    }
    NA_character_
  }

  items <- xml2::xml_find_all(doc, "//*[local-name()='item' or local-name()='entry']")
  feed_title <- xml2::xml_text(xml2::xml_find_first(
    doc, "/*/*[local-name()='title'] | /*/*[local-name()='channel']/*[local-name()='title']"
  ))
  site <- xml2::xml_text(xml2::xml_find_first(doc, "/*/*[local-name()='channel']/*[local-name()='link']"))
  # Known outlet (by feed or site address) -> its name; otherwise the feed title.
  source <- normalize_source(c(url, site))
  known <- source != c(url, site) & !is.na(source)
  source <- if (any(known)) source[known][1] else trimws(feed_title)
  rows <- lapply(items, function(it) {
    link_node <- node(it, "link")
    link <- xml2::xml_attr(link_node, "href")
    if (is.na(link)) link <- xml2::xml_text(link_node)
    list(
      # guid isPermaLink="false" is a feed-local number (e.g. Hankyoreh); use the link.
      id = if (is.na(id <- first_text(it, "guid", "id")) ||
               identical(xml2::xml_attr(node(it, "guid"), "isPermaLink"), "false")) link else id,
      title = first_text(it, "title"),
      text = first_text(it, "encoded", "description", "content", "summary"),
      date = first_text(it, "pubDate", "published", "updated", "date"),
      link = link
    )
  })
  text <- strip_html(vapply(rows, `[[`, "", "text"))
  text[!is.na(text) & !nzchar(text)] <- NA_character_ # image-only summaries
  date <- vapply(rows, `[[`, "", "date")
  if (length(rows) && all(is.na(date))) {
    rlang::warn(paste0("Feed items have no dates; `date` is NA: ", url))
  }
  tibble::tibble(
    id = strip_tracking(vapply(rows, `[[`, "", "id")),
    title = strip_html(vapply(rows, `[[`, "", "title")),
    text = text,
    date = date,
    source = rep(source, length(rows)),
    feed = rep(url, length(rows)),
    link = strip_tracking(vapply(rows, `[[`, "", "link"))
  )
}

strip_html <- function(x) {
  na <- is.na(x)
  x <- gsub("<[^>]*>", " ", x)
  ents <- c("&quot;" = "\"", "&apos;" = "'", "&#39;" = "'", "&lt;" = "<",
            "&gt;" = ">", "&nbsp;" = " ", "&middot;" = "\u00b7")
  for (e in names(ents)) x <- gsub(e, ents[[e]], x, fixed = TRUE)
  x <- gsub_num_entities(x)
  x <- gsub("&amp;", "&", x, fixed = TRUE) # last, so "&amp;quot;" stays literal
  x <- trimws(gsub("[[:space:]]+", " ", x))
  x[na] <- NA_character_
  x
}

gsub_num_entities <- function(x) {
  m <- gregexpr("&#[0-9]+;", x)
  regmatches(x, m) <- lapply(regmatches(x, m), function(e) {
    vapply(as.integer(gsub("\\D", "", e)), intToUtf8, "")
  })
  x
}

url_domain <- function(url) {
  host <- sub("[/:?#].*$", "", sub("^[a-z]+://", "", url, ignore.case = TRUE))
  sub("^www\\.", "", tolower(host))
}

# Drop tracking parameters (utm_*) so the same article keeps one id.
strip_tracking <- function(url) {
  url <- gsub("(?<=[?&])utm_[^=&#]*=[^&#]*(&|(?=#|$))", "", url, perl = TRUE)
  sub("[?&]+(?=#|$)", "", url, perl = TRUE)
}
