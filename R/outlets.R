# Bundled outlet table: key, name, aliases and domains ("|"-separated), rss.
outlets <- function() {
  path <- system.file("extdata", "outlets.csv", package = "knewsr")
  utils::read.csv(path, encoding = "UTF-8", stringsAsFactors = FALSE,
                  na.strings = "", colClasses = "character")
}

#' Built-in RSS feeds of Korean news outlets
#'
#' Lists the RSS feeds that [collect_rss()] knows by outlet key: the
#' all-articles feeds of seven national outlets (the top-stories feed for
#' Seoul Shinmun). The feed addresses were checked on 2026-11-28; outlets
#' may move or close their feeds at any time.
#'
#' @return A tibble with `key`, `name` (the outlet name used as `source`) and
#'   `rss`.
#' @examples
#' rss_feeds()
#' @export
rss_feeds <- function() {
  o <- outlets()
  tibble::as_tibble(o[!is.na(o$rss), c("key", "name", "rss")])
}

#' Normalize news outlet names
#'
#' Maps the different spellings of an outlet found in BigKinds exports,
#' Naver results and RSS feeds (Korean or English names, short names,
#' domains and article URLs) to one Korean outlet name, so that sources from
#' different inputs can be grouped together. Values that match no known
#' outlet are returned unchanged.
#'
#' Known outlets: the ten national outlets of [rss_feeds()] and the outlets
#' of the bundled BigKinds sample; see `system.file("extdata",
#' "outlets.csv", package = "knewsr")`.
#'
#' @param x Character vector of outlet names, domains or URLs.
#' @return A character vector the same length as `x`.
#' @examples
#' normalize_source(c("chosun.com", "https://www.hani.co.kr/arti/1.html",
#'                    "Yonhap", "unknown.kr", NA))
#' @export
normalize_source <- function(x) {
  stopifnot(is.character(x) || all(is.na(x)))
  x <- as.character(x)
  o <- outlets()
  key <- tolower(trimws(x))
  out <- x

  names_tbl <- rbind(
    data.frame(alias = o$name, name = o$name),
    data.frame(alias = unlist(strsplit(o$aliases[!is.na(o$aliases)], "|", fixed = TRUE)),
               name = rep(o$name[!is.na(o$aliases)],
                          lengths(strsplit(o$aliases[!is.na(o$aliases)], "|", fixed = TRUE))))
  )
  hit <- match(key, tolower(names_tbl$alias))
  out[!is.na(hit)] <- names_tbl$name[hit[!is.na(hit)]]

  # Domains and URLs: match the host or any parent domain ("news.chosun.com").
  todo <- is.na(hit) & !is.na(key) & grepl(".", key, fixed = TRUE)
  if (any(todo)) {
    doms <- strsplit(o$domains, "|", fixed = TRUE)
    dom_tbl <- data.frame(domain = unlist(doms), name = rep(o$name, lengths(doms)))
    host <- url_domain(key[todo])
    out[todo] <- vapply(host, function(h) {
      i <- which(h == dom_tbl$domain | endsWith(h, paste0(".", dom_tbl$domain)))
      if (length(i)) dom_tbl$name[i[1]] else NA_character_
    }, character(1))
    out[todo][is.na(out[todo])] <- x[todo][is.na(out[todo])]
  }
  out
}
