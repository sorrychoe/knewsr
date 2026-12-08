dated_news <- function() {
  partial_news(data.frame(
    title = c("정부, 내년 예산안 발표", "[속보] 정부, 내년 예산안 발표", "국회 본회의 개회", "예산 심사"),
    text = c("정부가 예산안을 냈다. 예산 규모는 크다.", "", NA, "국회 예산 심사가 시작됐다"),
    date = c("2024-01-01", "2024-01-01", "2024-01-03", "2024-01-15"),
    source = c("A", "B", "A", NA)
  ), quiet = TRUE)
}

test_that("count_articles fills empty periods with zero", {
  news <- dated_news()
  daily <- count_articles(news)
  expect_equal(nrow(daily), 15)
  expect_equal(daily$n[daily$date == as.Date("2024-01-01")], 2)
  expect_equal(sum(daily$n), 4)
  weekly <- count_articles(news, by = "source", unit = "week")
  expect_named(weekly, c("date", "source", "n"))
  expect_equal(weekly$n[weekly$source %in% "A"], c(2, 0, 0))
  expect_equal(count_articles(news, unit = "month")$n, 4)
})

test_that("count_articles validates input", {
  news <- dated_news()
  expect_error(count_articles(news, by = "nope"), "not found")
  news$date <- as.Date(NA)
  expect_error(count_articles(news), "no dates")
})

test_that("kwic_ko shows every match with its context", {
  k <- kwic_ko(dated_news(), "예산", window = 3)
  expect_named(k, c("doc_id", "pre", "match", "post"))
  expect_equal(k$doc_id, c("1", "1", "4"))
  expect_equal(k$pre, c("부가 ", "다. ", "국회 "))
  expect_equal(k$post, c("안을 ", " 규모", " 심사"))
  expect_equal(nrow(kwic_ko(dated_news(), "예산(안|\\s)", fixed = FALSE)), 3)
  expect_equal(nrow(kwic_ko(dated_news(), "없는말")), 0)
  expect_error(kwic_ko(dated_news(), ""))
})

test_that("dedup_similar groups near-duplicate titles", {
  news <- dated_news()
  # "정부,내년예산안발표" vs "[속보]정부,내년예산안발표": 9 of 13 bigrams shared
  marked <- dedup_similar(news, threshold = 0.6, action = "mark")
  expect_equal(marked$dup_group, c("1", "1", "3", "4"))
  expect_equal(dedup_similar(news, threshold = 0.6)$doc_id, c("1", "3", "4"))
  expect_equal(nrow(dedup_similar(news, threshold = 0.7)), 4)
  expect_equal(nrow(dedup_similar(news, threshold = 1)), 4)
  # chains of similar articles end up in one group
  chain <- partial_news(data.frame(title = c("가나다라마바", "가나다라마바사", "가나다라마바사아"), text = ""), quiet = TRUE)
  expect_equal(dedup_similar(chain, threshold = 0.8, action = "mark")$dup_group, rep("1", 3))
  expect_error(dedup_similar(news, threshold = 0))
})

test_that("count_dictionary counts categories, including empty ones", {
  tokens <- tibble::tibble(doc_id = c("1", "1", "2", "3"), source = c("A", "A", "B", "B"),
                           token = c("예산", "금리", "외교", "예산"))
  dict <- list(economy = c("예산", "금리"), diplomacy = "외교", none = "없음")
  total <- count_dictionary(tokens, dict)
  expect_equal(total$category, c("economy", "diplomacy", "none"))
  expect_equal(total$n, c(3, 1, 0))
  expect_equal(total$n_docs, c(2, 1, 0))
  by_src <- count_dictionary(tokens, dict, by = "source")
  expect_equal(by_src$n[by_src$source == "B"], c(1, 1, 0))
  expect_error(count_dictionary(tokens, list("예산")), "named list")
  expect_error(count_dictionary(tokens, dict, by = "nope"), "not found")
})
