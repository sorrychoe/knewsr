# knewsr (development version)

## Collection

* `collect_naver(content = TRUE)` replaces the headline and summary of Naver
  News results with the article's headline and body, read with the N2H4
  package (`delay` seconds between pages). Comments are not collected. Off
  by default: Naver's robots.txt disallows automated access to article
  pages.
* `collect_rss(outlet =)` collects the built-in feeds of seven outlets
  listed by the new `rss_feeds()`: Chosun Ilbo, Dong-A Ilbo, Hankyoreh,
  Kyunghyang Shinmun, Seoul Shinmun, Yonhap News and Hankyung. Any other
  feed URL still works.
* `collect_rss()` now names `source` after the outlet for known outlets,
  removes `utm_*` tracking parameters from links, uses the link as id when
  the guid is not a permalink, sets image-only summaries to `NA` and warns
  about feeds without dates.

## Preprocessing

* `tokenize_ko(engine =)` chooses the morphological analyser for text:
  `"mecab"` (MeCab-ko via RcppMeCab, the default) or `"kiwi"` (Kiwi via
  elbird, from <https://mrchypark.r-universe.dev>). Set it once with
  `options(knewsr.engine = "kiwi")`. The token table records the engine in
  its `"engine"` attribute.
* `normalize_source()` maps outlet names, short names, English names,
  domains and URLs to one Korean outlet name.
* `dedup_similar()` groups or drops near-duplicate articles by the Jaccard
  similarity of character n-grams of their titles or texts.

## Analysis

* `count_articles()` counts articles per day, week or month and group;
  `plot_volume()` draws the counts.
* `kwic_ko()` shows each match of a term with the characters around it.
* `count_dictionary()` counts tokens of user-defined categories.

## Bug fixes

* Timestamps with a UTC offset (RSS `pubDate`, ISO 8601) are converted to
  the calendar date in Korea instead of keeping the date as written, which
  shifted late-evening articles in UTC feeds to the previous day.
* `tokenize_ko()` with MeCab-ko no longer fails on a single document.

# knewsr 0.1.0

First release.

## Input and collection

* `read_news()` reads Excel, CSV/TSV (UTF-8 or CP949), JSON and JSONL news
  files, or a whole directory of them; `read_bigkinds()` is an alias for
  BigKinds exports.
* `as_news()` converts any news data frame to one standard schema
  (`doc_id`, `date`, `source`, `title`, `text`, `keyword`). It detects common
  column names (BigKinds headers, `headline`, `body`, `content`, `pubDate`,
  `press`, ...), parses many date formats element by element and warns about
  values it cannot parse, normalizes keyword separators and list columns, and
  can drop repeated articles (`dedup = TRUE`). It warns when no `title`,
  `date` or `source` column is found, naming the file when called from
  `read_news()`; pass `NA` for a field to leave it empty without a warning.
* `collect_naver()` collects articles from the Naver News Search API.
* `collect_rss()` collects articles from RSS 2.0 and Atom feeds.

## Preprocessing

* `clean_news()` removes bracketed headers, bylines and datelines, e-mail
  addresses, URLs and special characters.
* `stopwords_ko()` returns a default Korean news stopword list.
* `tokenize_ko()` builds a token table from keyword lists or, with
  RcppMeCab and MeCab-ko, from text; `ngrams_ko()` builds n-grams.

## Analysis

* `count_terms()`, `tf_idf()` and `summarise_corpus()`.
* `as_dtm()` and `as_tdm()` return sparse `Matrix` objects.
* `cooccurrence()` counts co-occurrence within documents or token windows.
* `keyness()` compares groups with the log-likelihood ratio (G2, default)
  or chi-square.
* `term_trend()` counts terms per day, week or month.

## Visualization

* `plot_terms()`, `plot_keyness()`, `plot_trend()`, `plot_wordcloud()` and
  `plot_network()` return ggplot objects.
