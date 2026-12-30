-- W1M3. Sakila로 배우는 SQL 분석
-- 실행: mysql -h 192.168.64.2 -u softeer_user -p -t sakila < mission.sql
-- 조회 권한만 있는 실습 사용자로 실행한다.

USE sakila;


-- ============================================================
-- 1. 데이터 확인
-- ============================================================

-- 1-1. 필요한 테이블 8개가 있는지 확인
SELECT table_name AS table_name
FROM information_schema.tables
WHERE table_schema = 'sakila'
  AND table_name IN ('customer', 'rental', 'payment', 'inventory',
                     'film', 'film_category', 'category', 'store')
ORDER BY table_name;

-- 1-2. 테이블별 행 수
SELECT 'customer' AS table_name, COUNT(*) AS row_count FROM customer
UNION ALL SELECT 'rental',        COUNT(*) FROM rental
UNION ALL SELECT 'payment',       COUNT(*) FROM payment
UNION ALL SELECT 'inventory',     COUNT(*) FROM inventory
UNION ALL SELECT 'film',          COUNT(*) FROM film
UNION ALL SELECT 'film_category', COUNT(*) FROM film_category
UNION ALL SELECT 'category',      COUNT(*) FROM category
UNION ALL SELECT 'store',         COUNT(*) FROM store;


-- ============================================================
-- 2. 데이터 관계와 그레인
-- ============================================================

-- 2-1. 연결 컬럼과 날짜 컬럼 중 NULL을 허용하는 컬럼 찾기
SELECT table_name AS table_name, column_name AS column_name, data_type AS data_type
FROM information_schema.columns
WHERE table_schema = 'sakila'
  AND table_name IN ('customer', 'rental', 'payment', 'inventory',
                     'film', 'film_category', 'category', 'store')
  AND is_nullable = 'YES'
  AND (column_name LIKE '%\_id' OR data_type IN ('date', 'datetime', 'timestamp', 'year'))
ORDER BY table_name, column_name;

-- 2-2. 위 컬럼에 실제로 NULL이 몇 건 있는지 확인
SELECT 'rental.return_date' AS column_name, COUNT(*) AS total_rows, COUNT(*) - COUNT(return_date) AS null_rows FROM rental
UNION ALL SELECT 'payment.rental_id',         COUNT(*), COUNT(*) - COUNT(rental_id)            FROM payment
UNION ALL SELECT 'payment.last_update',       COUNT(*), COUNT(*) - COUNT(last_update)          FROM payment
UNION ALL SELECT 'customer.last_update',      COUNT(*), COUNT(*) - COUNT(last_update)          FROM customer
UNION ALL SELECT 'film.original_language_id', COUNT(*), COUNT(*) - COUNT(original_language_id) FROM film
UNION ALL SELECT 'film.release_year',         COUNT(*), COUNT(*) - COUNT(release_year)         FROM film;


-- ============================================================
-- 3. STEP 0 - 진단 문제
-- ============================================================

-- 0-1. 활성 고객을 성, 이름 순으로 조회
SELECT customer_id, last_name, first_name
FROM customer
WHERE active = 1
ORDER BY last_name, first_name;

-- 0-2. 대여료가 4 이상인 영화의 제목과 등급
SELECT title, rating
FROM film
WHERE rental_rate >= 4;

-- 0-3. 등급별 영화 수와 평균 대여료
SELECT rating,
       COUNT(*)                   AS film_count,
       ROUND(AVG(rental_rate), 2) AS avg_rental_rate
FROM film
GROUP BY rating
ORDER BY rating;

-- 0-4. 고객 이름, 이메일, 소속 매장 번호
SELECT c.first_name, c.last_name, c.email, s.store_id
FROM customer AS c
JOIN store AS s ON s.store_id = c.store_id
ORDER BY c.customer_id;

-- 0-5. 평균 대여료보다 대여료가 높은 영화
SELECT title, rental_rate
FROM film
WHERE rental_rate > (SELECT AVG(rental_rate) FROM film)
ORDER BY rental_rate DESC, title;


-- ============================================================
-- 4. STEP 1 - 다중 JOIN과 집계
-- ============================================================

-- 1-1. 카테고리별 대여 건수와 총 매출
-- 비즈니스 질문: 어떤 카테고리가 가장 많이 팔리는가?
-- 사용한 테이블: category, film_category, inventory, rental, payment
-- JOIN 결과의 한 행: 결제 한 건 (대여와 결제가 1:1이라 대여 한 건과 같다)
SELECT cat.name                    AS category_name,
       COUNT(DISTINCT r.rental_id) AS rental_count,
       SUM(p.amount)               AS total_sales
FROM category AS cat
JOIN film_category AS fc ON fc.category_id = cat.category_id
JOIN inventory     AS i  ON i.film_id      = fc.film_id
JOIN rental        AS r  ON r.inventory_id = i.inventory_id
LEFT JOIN payment  AS p  ON p.rental_id    = r.rental_id
GROUP BY cat.category_id, cat.name
ORDER BY total_sales DESC;

-- 1-2. 한 번도 대여하지 않은 고객
-- 비즈니스 질문: 가입만 하고 이용하지 않은 고객은 누구인가?
-- 사용한 테이블: customer, rental
-- JOIN 결과의 한 행: 대여 한 건 (대여가 없는 고객은 rental 쪽이 NULL인 한 행)
SELECT c.customer_id, c.first_name, c.last_name, c.email
FROM customer AS c
LEFT JOIN rental AS r ON r.customer_id = c.customer_id
WHERE r.rental_id IS NULL;

-- 1-2 확인. 0건이 맞는지 다른 방법으로 확인: 전체 고객 수 = 대여 이력이 있는 고객 수
SELECT (SELECT COUNT(*) FROM customer)                  AS all_customers,
       (SELECT COUNT(DISTINCT customer_id) FROM rental) AS customers_with_rental;

-- 1-3. 대여 횟수가 30회 이상인 고객
-- 비즈니스 질문: 자주 이용하는 단골 고객은 누구이고 얼마를 썼는가?
-- 사용한 테이블: customer, rental, payment
-- JOIN 결과의 한 행: 대여 한 건 (결제와 1:1)
SELECT c.customer_id, c.first_name, c.last_name,
       COUNT(DISTINCT r.rental_id) AS rental_count,
       SUM(p.amount)               AS total_payment
FROM customer AS c
JOIN rental       AS r ON r.customer_id = c.customer_id
LEFT JOIN payment AS p ON p.rental_id   = r.rental_id
GROUP BY c.customer_id, c.first_name, c.last_name
HAVING COUNT(DISTINCT r.rental_id) >= 30
ORDER BY rental_count DESC, total_payment DESC;

-- 1-4. 매장별 활성 고객 수, 전체 대여 건수, 총 매출
-- 비즈니스 질문: 각 매장의 고객은 얼마나 활동하고 얼마를 쓰는가?
-- 사용한 테이블: store, customer, rental, payment
-- 매장 기준: 고객이 소속된 매장
-- JOIN 결과의 한 행: 대여 한 건
SELECT s.store_id,
       COUNT(DISTINCT CASE WHEN c.active = 1 THEN c.customer_id END) AS active_customers,
       COUNT(DISTINCT r.rental_id)                                   AS rental_count,
       SUM(p.amount)                                                 AS total_sales
FROM store AS s
JOIN customer     AS c ON c.store_id    = s.store_id
LEFT JOIN rental  AS r ON r.customer_id = c.customer_id
LEFT JOIN payment AS p ON p.rental_id   = r.rental_id
GROUP BY s.store_id
ORDER BY s.store_id;

-- 1-4 비교 (1). DISTINCT가 없으면 고객이 대여 횟수만큼 중복해서 세어진다
SELECT s.store_id,
       COUNT(DISTINCT CASE WHEN c.active = 1 THEN c.customer_id END) AS with_distinct,
       COUNT(CASE WHEN c.active = 1 THEN c.customer_id END)          AS without_distinct
FROM store AS s
JOIN customer    AS c ON c.store_id    = s.store_id
LEFT JOIN rental AS r ON r.customer_id = c.customer_id
GROUP BY s.store_id
ORDER BY s.store_id;

-- 1-4 비교 (2). 대여한 재고가 있는 매장을 기준으로 했을 때
SELECT i.store_id,
       COUNT(DISTINCT r.rental_id) AS rental_count,
       SUM(p.amount)               AS total_sales
FROM inventory AS i
JOIN rental       AS r ON r.inventory_id = i.inventory_id
LEFT JOIN payment AS p ON p.rental_id    = r.rental_id
GROUP BY i.store_id
ORDER BY i.store_id;


-- ============================================================
-- 5. STEP 2 - 서브쿼리, CTE, 조건부 로직
-- ============================================================

-- 2-1. 고객별 평균 결제액보다 큰 금액을 결제한 내역
-- 비즈니스 질문: 고객이 평소보다 많이 쓴 결제는 무엇인가?
-- 사용한 테이블: payment
-- 결과의 한 행: 결제 한 건
WITH customer_avg AS (
    SELECT customer_id, AVG(amount) AS avg_amount
    FROM payment
    GROUP BY customer_id
)
SELECT p.customer_id, p.payment_id, p.payment_date, p.amount,
       ROUND(ca.avg_amount, 2) AS customer_avg_amount
FROM payment AS p
JOIN customer_avg AS ca ON ca.customer_id = p.customer_id
WHERE p.amount > ca.avg_amount
ORDER BY p.customer_id, p.payment_date, p.payment_id;

-- 2-2. 총 결제액으로 나눈 고객 등급별 고객 수와 총 매출
-- 비즈니스 질문: VIP 고객은 몇 명이고 매출에서 얼마나 차지하는가?
-- 사용한 테이블: customer, payment
-- 결과의 한 행: 등급 하나
WITH customer_total AS (
    SELECT c.customer_id, COALESCE(SUM(p.amount), 0) AS total_payment
    FROM customer AS c
    LEFT JOIN payment AS p ON p.customer_id = c.customer_id
    GROUP BY c.customer_id
),
customer_grade AS (
    SELECT customer_id, total_payment,
           CASE
               WHEN total_payment >= 150 THEN 'VIP'
               WHEN total_payment >= 75  THEN 'NORMAL'
               ELSE 'LIGHT'
           END AS grade
    FROM customer_total
)
SELECT grade,
       COUNT(*)           AS customer_count,
       SUM(total_payment) AS total_sales
FROM customer_grade
GROUP BY grade
ORDER BY FIELD(grade, 'VIP', 'NORMAL', 'LIGHT');

-- 2-3. 월별 매출과 전월 대비 증감액
-- 비즈니스 질문: 매출이 지난달보다 늘었는가, 줄었는가?
-- 사용한 테이블: payment
-- 결과의 한 행: 한 달 (결제가 없는 달 포함)
-- 결제가 없는 달을 0으로 채운 뒤 LAG를 써서, 앞 행이 항상 진짜 전월이 되게 한다.
WITH RECURSIVE monthly_sales AS (
    SELECT CAST(DATE_FORMAT(payment_date, '%Y-%m-01') AS DATE) AS month_start,
           SUM(amount) AS sales,
           COUNT(*)    AS payment_count
    FROM payment
    GROUP BY month_start
),
calendar AS (
    SELECT MIN(month_start) AS month_start, MAX(month_start) AS last_month
    FROM monthly_sales
    UNION ALL
    SELECT month_start + INTERVAL 1 MONTH, last_month
    FROM calendar
    WHERE month_start < last_month
),
filled AS (
    SELECT cal.month_start,
           COALESCE(ms.sales, 0)         AS sales,
           COALESCE(ms.payment_count, 0) AS payment_count
    FROM calendar AS cal
    LEFT JOIN monthly_sales AS ms ON ms.month_start = cal.month_start
)
SELECT DATE_FORMAT(month_start, '%Y-%m')              AS sales_month,
       payment_count,
       sales,
       LAG(sales) OVER (ORDER BY month_start)         AS prev_month_sales,
       sales - LAG(sales) OVER (ORDER BY month_start) AS diff
FROM filled
ORDER BY month_start;

-- 2-3 비교. 빈 달을 채우지 않으면 2006-02의 "전월"이 2005-08이 된다
WITH monthly_sales AS (
    SELECT DATE_FORMAT(payment_date, '%Y-%m') AS sales_month, SUM(amount) AS sales
    FROM payment
    GROUP BY sales_month
)
SELECT sales_month, sales,
       LAG(sales_month) OVER (ORDER BY sales_month)   AS lag_month,
       LAG(sales) OVER (ORDER BY sales_month)         AS lag_sales,
       sales - LAG(sales) OVER (ORDER BY sales_month) AS diff
FROM monthly_sales
ORDER BY sales_month;

-- 2-3 참고 (1). 월별로 결제가 며칠에 걸쳐 있는가?
SELECT DATE_FORMAT(payment_date, '%Y-%m') AS sales_month,
       COUNT(DISTINCT DATE(payment_date)) AS active_days,
       COUNT(DISTINCT payment_date)       AS distinct_times,
       COUNT(*)                           AS payment_count,
       MIN(payment_date)                  AS first_payment,
       MAX(payment_date)                  AS last_payment
FROM payment
GROUP BY sales_month
ORDER BY sales_month;

-- 2-3 참고 (2). 같은 시각에 가장 많이 몰린 대여
SELECT rental_date, COUNT(*) AS rental_count
FROM rental
GROUP BY rental_date
ORDER BY rental_count DESC, rental_date
LIMIT 3;

-- 2-3 참고 (3). 몰린 대여, 미반납, 0원 결제는 서로 관련이 있는가?
SELECT CASE WHEN r.rental_date = '2006-02-14 15:16:03'
            THEN 'bulk (2006-02-14 15:16:03)' ELSE 'others' END AS rental_group,
       COUNT(*)                   AS rental_count,
       SUM(r.return_date IS NULL) AS not_returned,
       SUM(p.amount = 0)          AS zero_payment,
       SUM(p.amount)              AS sales
FROM rental AS r
JOIN payment AS p ON p.rental_id = r.rental_id
GROUP BY rental_group
ORDER BY rental_group;

-- 2-3 참고 (4). 금액 이상값: NULL, 0원, 최댓값
SELECT SUM(amount IS NULL)   AS null_amount,
       SUM(amount = 0)       AS zero_amount,
       MIN(amount)           AS min_amount,
       ROUND(AVG(amount), 2) AS avg_amount,
       MAX(amount)           AS max_amount
FROM payment;


-- ============================================================
-- 6. STEP 3 - 검증 쿼리
-- ============================================================

-- 검증 1. 카테고리별 매출 (STEP 1-1)
-- 가설: 다중 JOIN을 해도 빠지거나 두 번 더해진 결제가 없다.

-- V1-1. 카테고리별 매출의 합 = 전체 매출인가?
WITH category_sales AS (
    SELECT fc.category_id, SUM(p.amount) AS sales
    FROM film_category AS fc
    JOIN inventory AS i ON i.film_id      = fc.film_id
    JOIN rental    AS r ON r.inventory_id = i.inventory_id
    JOIN payment   AS p ON p.rental_id    = r.rental_id
    GROUP BY fc.category_id
)
SELECT (SELECT SUM(sales)  FROM category_sales) AS category_sum,
       (SELECT SUM(amount) FROM payment)        AS payment_sum,
       (SELECT SUM(sales)  FROM category_sales)
     - (SELECT SUM(amount) FROM payment)        AS diff;

-- V1-2. JOIN 뒤에도 결제 번호가 한 번씩만 나오는가?
SELECT COUNT(*)                                AS joined_rows,
       COUNT(DISTINCT p.payment_id)            AS distinct_payments,
       COUNT(*) - COUNT(DISTINCT p.payment_id) AS duplicated_rows,
       (SELECT COUNT(*) FROM payment)          AS all_payments
FROM payment AS p
JOIN rental        AS r  ON r.rental_id    = p.rental_id
JOIN inventory     AS i  ON i.inventory_id = r.inventory_id
JOIN film_category AS fc ON fc.film_id     = i.film_id;

-- V1-3. 근거: 영화마다 카테고리는 하나, 대여마다 결제는 하나인가?
SELECT 'categories per film' AS relation, MIN(cnt) AS min_cnt, MAX(cnt) AS max_cnt
FROM (SELECT f.film_id, COUNT(fc.category_id) AS cnt
      FROM film AS f
      LEFT JOIN film_category AS fc ON fc.film_id = f.film_id
      GROUP BY f.film_id) AS a
UNION ALL
SELECT 'payments per rental', MIN(cnt), MAX(cnt)
FROM (SELECT r.rental_id, COUNT(p.payment_id) AS cnt
      FROM rental AS r
      LEFT JOIN payment AS p ON p.rental_id = r.rental_id
      GROUP BY r.rental_id) AS b;

-- 검증 2. 고객 등급별 매출 (STEP 2-2)
-- 가설: 모든 결제는 그 대여를 한 고객에게 연결되어 있어, 고객별 총 결제액과 등급을 믿을 수 있다.

-- V2-1. 대여 이력이나 결제 이력 중 한쪽만 있는 고객이 있는가?
SELECT SUM(has_rental = 1 AND has_payment = 0) AS rental_only,
       SUM(has_rental = 0 AND has_payment = 1) AS payment_only,
       SUM(has_rental = 1 AND has_payment = 1) AS both_exist
FROM (SELECT c.customer_id,
             EXISTS (SELECT 1 FROM rental  AS r WHERE r.customer_id = c.customer_id) AS has_rental,
             EXISTS (SELECT 1 FROM payment AS p WHERE p.customer_id = c.customer_id) AS has_payment
      FROM customer AS c) AS t;

-- V2-2. 결제한 고객과 대여한 고객이 같은가?
SELECT COUNT(*)                                         AS all_payments,
       COALESCE(SUM(r.rental_id IS NULL), 0)            AS no_rental,
       COALESCE(SUM(p.customer_id <> r.customer_id), 0) AS different_customer
FROM payment AS p
LEFT JOIN rental AS r ON r.rental_id = p.rental_id;

-- V2-3. 등급별 고객 수와 매출의 합이 전체와 같은가?
WITH customer_total AS (
    SELECT c.customer_id, COALESCE(SUM(p.amount), 0) AS total_payment
    FROM customer AS c
    LEFT JOIN payment AS p ON p.customer_id = c.customer_id
    GROUP BY c.customer_id
),
grade_summary AS (
    SELECT CASE
               WHEN total_payment >= 150 THEN 'VIP'
               WHEN total_payment >= 75  THEN 'NORMAL'
               ELSE 'LIGHT'
           END                AS grade,
           COUNT(*)           AS customer_count,
           SUM(total_payment) AS total_sales
    FROM customer_total
    GROUP BY grade
)
SELECT SUM(customer_count)               AS grade_customers,
       (SELECT COUNT(*) FROM customer)   AS all_customers,
       SUM(total_sales)                  AS grade_sales,
       (SELECT SUM(amount) FROM payment) AS all_sales
FROM grade_summary;


-- ============================================================
-- 7. 보너스
-- ============================================================

-- B-1. 카테고리별 총 매출 상위 3개 영화
WITH film_sales AS (
    SELECT cat.name AS category_name, f.film_id, f.title, SUM(p.amount) AS total_sales
    FROM payment AS p
    JOIN rental        AS r   ON r.rental_id     = p.rental_id
    JOIN inventory     AS i   ON i.inventory_id  = r.inventory_id
    JOIN film          AS f   ON f.film_id       = i.film_id
    JOIN film_category AS fc  ON fc.film_id      = f.film_id
    JOIN category      AS cat ON cat.category_id = fc.category_id
    GROUP BY cat.name, f.film_id, f.title
),
ranked AS (
    SELECT category_name, film_id, title, total_sales,
           RANK() OVER (PARTITION BY category_name ORDER BY total_sales DESC) AS sales_rank
    FROM film_sales
)
SELECT category_name, title, total_sales, sales_rank
FROM ranked
WHERE sales_rank <= 3
ORDER BY category_name, sales_rank, title;

-- B-1 확인. 상위 3위 안의 동점
WITH film_sales AS (
    SELECT cat.name AS category_name, i.film_id, SUM(p.amount) AS total_sales
    FROM payment AS p
    JOIN rental        AS r   ON r.rental_id     = p.rental_id
    JOIN inventory     AS i   ON i.inventory_id  = r.inventory_id
    JOIN film_category AS fc  ON fc.film_id      = i.film_id
    JOIN category      AS cat ON cat.category_id = fc.category_id
    GROUP BY cat.name, i.film_id
),
ranked AS (
    SELECT category_name, total_sales,
           RANK() OVER (PARTITION BY category_name ORDER BY total_sales DESC) AS sales_rank
    FROM film_sales
)
SELECT category_name, sales_rank, total_sales, COUNT(*) AS tied_films
FROM ranked
WHERE sales_rank <= 3
GROUP BY category_name, sales_rank, total_sales
HAVING COUNT(*) > 1
ORDER BY category_name, sales_rank;

-- B-1 다른 방식. 서브쿼리: 같은 카테고리에서 나보다 많이 팔린 영화가 3개 미만
WITH film_sales AS (
    SELECT cat.name AS category_name, f.film_id, f.title, SUM(p.amount) AS total_sales
    FROM payment AS p
    JOIN rental        AS r   ON r.rental_id     = p.rental_id
    JOIN inventory     AS i   ON i.inventory_id  = r.inventory_id
    JOIN film          AS f   ON f.film_id       = i.film_id
    JOIN film_category AS fc  ON fc.film_id      = f.film_id
    JOIN category      AS cat ON cat.category_id = fc.category_id
    GROUP BY cat.name, f.film_id, f.title
)
SELECT fs.category_name, fs.title, fs.total_sales,
       (SELECT COUNT(*) FROM film_sales AS x
        WHERE x.category_name = fs.category_name AND x.total_sales > fs.total_sales) + 1 AS sales_rank
FROM film_sales AS fs
WHERE (SELECT COUNT(*) FROM film_sales AS x
       WHERE x.category_name = fs.category_name AND x.total_sales > fs.total_sales) < 3
ORDER BY fs.category_name, sales_rank, fs.title;

-- B-2. 월별, 매장별 월간 결제액 상위 5명 (매장: 고객이 소속된 매장)
-- 결과의 그레인: 월 x 매장 x 고객
WITH monthly_customer AS (
    SELECT DATE_FORMAT(p.payment_date, '%Y-%m') AS sales_month,
           c.store_id, c.customer_id, c.first_name, c.last_name,
           SUM(p.amount) AS monthly_payment
    FROM payment AS p
    JOIN customer AS c ON c.customer_id = p.customer_id
    GROUP BY sales_month, c.store_id, c.customer_id, c.first_name, c.last_name
),
ranked AS (
    SELECT mc.*,
           ROW_NUMBER() OVER (PARTITION BY sales_month, store_id
                              ORDER BY monthly_payment DESC, customer_id) AS row_num
    FROM monthly_customer AS mc
)
SELECT sales_month, store_id, row_num, customer_id, first_name, last_name, monthly_payment
FROM ranked
WHERE row_num <= 5
ORDER BY sales_month, store_id, row_num;

-- B-3. 고객별 가장 최근 대여 1건 (같은 시각이면 rental_id가 큰 것)
WITH ranked AS (
    SELECT customer_id, rental_id, rental_date, return_date,
           ROW_NUMBER() OVER (PARTITION BY customer_id
                              ORDER BY rental_date DESC, rental_id DESC) AS row_num
    FROM rental
)
SELECT customer_id, rental_id, rental_date, return_date
FROM ranked
WHERE row_num = 1
ORDER BY customer_id;

-- B-4. 고객별 월 결제액과 누적 결제액
WITH monthly_customer AS (
    SELECT customer_id, DATE_FORMAT(payment_date, '%Y-%m') AS sales_month,
           SUM(amount) AS monthly_payment
    FROM payment
    GROUP BY customer_id, sales_month
)
SELECT customer_id, sales_month, monthly_payment,
       SUM(monthly_payment) OVER (PARTITION BY customer_id ORDER BY sales_month
                                  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_payment
FROM monthly_customer
ORDER BY customer_id, sales_month;

-- B-5. 카테고리별 매출 쿼리(STEP 1-1)의 실행 계획
EXPLAIN
SELECT cat.name, COUNT(DISTINCT r.rental_id), SUM(p.amount)
FROM category AS cat
JOIN film_category AS fc ON fc.category_id = cat.category_id
JOIN inventory     AS i  ON i.film_id      = fc.film_id
JOIN rental        AS r  ON r.inventory_id = i.inventory_id
LEFT JOIN payment  AS p  ON p.rental_id    = r.rental_id
GROUP BY cat.category_id, cat.name;
