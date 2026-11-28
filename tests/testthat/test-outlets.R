test_that("rss_feeds lists the seven outlets with feeds", {
  feeds <- rss_feeds()
  expect_named(feeds, c("key", "name", "rss"))
  expect_equal(nrow(feeds), 7)
  expect_false(any(c("joongang", "hankookilbo", "mk") %in% feeds$key))
  expect_match(feeds$rss, "^https://")
})

test_that("normalize_source unifies names, aliases, domains and URLs", {
  x <- c("조선일보", "chosun.com", "https://news.chosun.com/a", "The Chosun Ilbo",
         "한경", "www.hankyung.com", "Yonhap", "yonhapnews.co.kr", "한국경제신문")
  expect_equal(normalize_source(x),
               c(rep("조선일보", 4), rep("한국경제", 2), rep("연합뉴스", 2), "한국경제"))
  expect_equal(normalize_source(c("unknown.kr", "모름", NA)), c("unknown.kr", "모름", NA))
  expect_equal(normalize_source(character()), character())
})

test_that("normalize_source keeps BigKinds outlet names", {
  src <- unique(president_lee_2026_08[["언론사"]])
  expect_equal(normalize_source(src), src)
})

test_that("BigKinds, Naver and RSS sources line up after normalization", {
  bigkinds <- "한겨레"
  naver <- url_domain("https://www.hani.co.kr/arti/politics/1.html") # collect_naver's source
  rss <- collect_rss(test_path("fixtures", "rss", "khan.xml"))$source[1]
  expect_equal(normalize_source(c(bigkinds, naver)), c("한겨레", "한겨레"))
  expect_equal(normalize_source(c("경향신문", "khan.co.kr")), c(rss, rss))
})
