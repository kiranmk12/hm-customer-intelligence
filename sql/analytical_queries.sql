

USE hm_customer_intelligence



/* ------------------------------------------------
   Query 1 : Monthly Revenue Trend
   Business Purpose : identify seasonal patterns
   and year over year revenue growth
   ------------------------------------------------ */
SELECT 
    year,
    month,
    COUNT(*)                        AS total_transactions,
    COUNT(DISTINCT customer_id)     AS unique_customers,
    ROUND(SUM(price), 2)            AS total_revenue,
    ROUND(AVG(price), 2)            AS avg_transaction_value
FROM FactTransactions
GROUP BY year, month
ORDER BY year, month;



/* ------------------------------------------------
   Query 2 : Revenue by Customer Segment
   Business Purpose : identify which segments drive
   the most revenue and CLV
   Window Function : rank segments by revenue
   ------------------------------------------------ */
SELECT 
    dc.segment,
    COUNT(DISTINCT ft.customer_id)      AS customer_count,
    ROUND(SUM(ft.price), 2)             AS total_revenue,
    ROUND(AVG(ft.price), 2)             AS avg_transaction_value,
    ROUND(AVG(dc.predicted_clv), 2)     AS avg_predicted_clv,
    ROUND(AVG(dc.churn_probability), 3) AS avg_churn_probability,
    ROUND(SUM(ft.price) * 100.0 / 
        SUM(SUM(ft.price)) OVER(), 2)   AS revenue_pct,
    RANK() OVER(
        ORDER BY SUM(ft.price) DESC
    )                                    AS revenue_rank
FROM FactTransactions ft
JOIN DimCustomer dc 
    ON ft.customer_id = dc.customer_id
GROUP BY dc.segment
ORDER BY total_revenue DESC;





/* ------------------------------------------------
   Query 3 : Customer Cohort Retention Analysis
   Business Purpose : track what percentage of 
   customers acquired each month return to purchase
   in subsequent months. Identifies retention trends
   and drop off points in customer lifecycle.
   Window Function : DENSE_RANK to assign cohort
   ------------------------------------------------ */
WITH FirstPurchase AS (
    -- Get each customer's first purchase month
    SELECT 
        customer_id,
        MIN(t_dat) AS first_purchase_date,
        DATEFROMPARTS(YEAR(MIN(t_dat)), MONTH(MIN(t_dat)), 1) AS cohort_month
    FROM FactTransactions
    GROUP BY customer_id
),
CohortActivity AS (
    -- Calculate how many months after cohort each purchase was made
    SELECT 
        fp.cohort_month,
        ft.customer_id,
        DATEDIFF(MONTH, fp.cohort_month, ft.t_dat) AS months_since_acquisition
    FROM FactTransactions ft
    JOIN FirstPurchase fp ON ft.customer_id = fp.customer_id
),
CohortSize AS (
    -- Count customers in each cohort
    SELECT 
        cohort_month,
        COUNT(DISTINCT customer_id) AS cohort_size
    FROM FirstPurchase
    GROUP BY cohort_month
),
RetentionData AS (
    -- Count active customers per cohort per month
    SELECT 
        cohort_month,
        months_since_acquisition,
        COUNT(DISTINCT customer_id) AS active_customers
    FROM CohortActivity
    GROUP BY cohort_month, months_since_acquisition
)
-- Final cohort retention table
SELECT 
    rd.cohort_month,
    cs.cohort_size,
    rd.months_since_acquisition,
    rd.active_customers,
    ROUND(rd.active_customers * 100.0 / cs.cohort_size, 2) AS retention_rate
FROM RetentionData rd
JOIN CohortSize cs ON rd.cohort_month = cs.cohort_month
WHERE rd.months_since_acquisition <= 12
ORDER BY rd.cohort_month, rd.months_since_acquisition;



/* ------------------------------------------------
   Query 4 : Top Customer Ranking
   Business Purpose : identify highest value customers
   ranked by revenue, frequency and intervention
   priority for targeted retention campaigns
   Window Functions : RANK, NTILE, running total
   ------------------------------------------------ */
WITH CustomerMetrics AS (
    SELECT 
        ft.customer_id,
        COUNT(*)                                    AS total_transactions,
        ROUND(SUM(ft.price), 2)                     AS total_revenue,
        ROUND(AVG(ft.price), 2)                     AS avg_order_value,
        MIN(ft.t_dat)                               AS first_purchase,
        MAX(ft.t_dat)                               AS last_purchase,
        DATEDIFF(DAY, MIN(ft.t_dat), MAX(ft.t_dat)) AS customer_lifetime_days
    FROM FactTransactions ft
    GROUP BY ft.customer_id
),
CustomerRanked AS (
    SELECT 
        cm.customer_id,         cm.total_transactions,
        cm.total_revenue,       cm.avg_order_value,
        cm.first_purchase,      cm.last_purchase,
        cm.customer_lifetime_days,
        dc.segment,             dc.predicted_clv,
        dc.churn_probability,   dc.intervention_priority,

        RANK() OVER(ORDER BY cm.total_revenue DESC)       AS revenue_rank,
        RANK() OVER(ORDER BY cm.total_transactions DESC)  AS frequency_rank,
        NTILE(10) OVER(ORDER BY cm.total_revenue DESC)    AS revenue_decile,

        SUM(cm.total_revenue) OVER(
            ORDER BY cm.total_revenue DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS running_revenue_total

    FROM CustomerMetrics cm
    JOIN DimCustomer dc ON cm.customer_id = dc.customer_id
)
SELECT TOP 20
    customer_id,            segment,
    total_transactions,     total_revenue,
    avg_order_value,        predicted_clv,
    churn_probability,      intervention_priority,
    revenue_rank,           frequency_rank,
    revenue_decile,         running_revenue_total
FROM CustomerRanked
ORDER BY revenue_rank;



/* ------------------------------------------------
   Query 5 : Product Affinity Analysis
   Business Purpose : identify which product 
   categories drive the most revenue per segment
   and which combinations customers buy together
   Window Function : RANK OVER PARTITION BY segment
   ------------------------------------------------ */
WITH ProductSegment AS (
    SELECT 
        dc.segment,
        dp.product_group_name,
        dp.index_group_name,
        COUNT(*)                    AS purchase_count,
        COUNT(DISTINCT ft.customer_id) AS unique_customers,
        ROUND(SUM(ft.price), 2)     AS total_revenue,
        ROUND(AVG(ft.price), 2)     AS avg_price
    FROM FactTransactions ft
    JOIN DimCustomer dc ON ft.customer_id = dc.customer_id
    JOIN DimProduct dp  ON ft.article_id  = dp.article_id
    GROUP BY dc.segment, dp.product_group_name, dp.index_group_name
),
ProductRanked AS (
    SELECT 
        segment,
        product_group_name,
        index_group_name,
        purchase_count,
        unique_customers,
        total_revenue,
        avg_price,
        RANK() OVER(
            PARTITION BY segment
            ORDER BY total_revenue DESC
        ) AS rank_within_segment
    FROM ProductSegment
)
SELECT 
    segment,
    product_group_name,
    index_group_name,
    purchase_count,
    unique_customers,
    total_revenue,
    avg_price,
    rank_within_segment
FROM ProductRanked
WHERE rank_within_segment <= 5
ORDER BY segment, rank_within_segment;



/* ------------------------------------------------
   Stored Procedure : Weekly Churn Report
   Business Purpose : generates a ready to use
   weekly report of highest priority customers
   for the CRM and retention team
   Parameters : 
   @TopN - how many customers to return
   @MinChurnProbability - minimum churn threshold
   ------------------------------------------------ */
CREATE PROCEDURE sp_WeeklyChurnReport
    @TopN                INT   = 100,
    @MinChurnProbability FLOAT = 0.5
AS
BEGIN
    SET NOCOUNT ON;

    -- Summary statistics
    SELECT
        'Weekly Churn Report'           AS report_name,
        CAST(GETDATE() AS DATE)         AS report_date,
        COUNT(*)                        AS total_customers_at_risk,
        ROUND(AVG(churn_probability),3) AS avg_churn_probability,
        ROUND(SUM(predicted_clv),2)     AS total_revenue_at_risk,
        ROUND(AVG(predicted_clv),2)     AS avg_clv_at_risk
    FROM DimCustomer
    WHERE churn_probability >= @MinChurnProbability;

    -- Top N priority customers for intervention
    SELECT TOP (@TopN)
        customer_id,
        segment,
        ROUND(churn_probability, 3)     AS churn_probability,
        ROUND(predicted_clv, 2)         AS predicted_clv,
        ROUND(intervention_priority, 2) AS intervention_priority,
        recency,
        frequency,
        ROUND(monetary, 2)              AS monetary,
        CAST(GETDATE() AS DATE)         AS report_date
    FROM DimCustomer
    WHERE churn_probability >= @MinChurnProbability
    ORDER BY intervention_priority DESC;

END;

-- Test 1 - default parameters (top 100, churn probability above 50%)
EXEC sp_WeeklyChurnReport;

-- Test 2 - top 50 customers with churn probability above 70%
EXEC sp_WeeklyChurnReport @TopN = 50, @MinChurnProbability = 0.7;

-- Test 3 - top 200 customers with churn probability above 30%
EXEC sp_WeeklyChurnReport @TopN = 200, @MinChurnProbability = 0.3;





/* ------------------------------------------------
   View : vw_CustomerIntelligence
   
   Business Purpose :
   Centralises risk and value classification logic
   in one place. Thresholds for risk_category and
   value_category are defined once here — any change
   automatically reflects across all reports without
   updating multiple queries individually.
   ------------------------------------------------ */
CREATE VIEW vw_CustomerIntelligence AS
SELECT
    dc.customer_id,
    dc.segment,
    dc.recency,
    dc.frequency,
    dc.monetary,
    dc.r_score,
    dc.f_score,
    dc.m_score,
    dc.rfm_total,
    dc.avg_order_value,
    dc.predicted_clv,
    dc.churn_probability,
    dc.churn_predicted,
    dc.intervention_priority,
    CASE 
        WHEN dc.churn_probability >= 0.7 THEN 'High Risk'
        WHEN dc.churn_probability >= 0.4 THEN 'Medium Risk'
        ELSE 'Low Risk'
    END AS risk_category,
    CASE
        WHEN dc.predicted_clv >= 1000 THEN 'High Value'
        WHEN dc.predicted_clv >= 300  THEN 'Medium Value'
        ELSE 'Low Value'
    END AS value_category
FROM DimCustomer dc;

SELECT TOP 10 * FROM vw_CustomerIntelligence
ORDER BY intervention_priority DESC;




/* ------------------------------------------------
   View : vw_Top100Priority
   Business Purpose : 
   Pre-filters top 100 highest priority customers
   ranked by intervention priority score.
   Created specifically for Power BI consumption
   to avoid row limit issues in DirectQuery mode.
   Aggregation and filtering done at database level
   following best practice for BI reporting.
   ------------------------------------------------ */

CREATE VIEW vw_Top100Priority AS
SELECT TOP 100
    customer_id,
    segment,
    ROUND(churn_probability, 3)     AS churn_probability,
    ROUND(predicted_clv, 2)         AS predicted_clv,
    ROUND(intervention_priority, 2) AS intervention_priority,
    recency,
    frequency,
    ROUND(monetary, 2)              AS monetary
FROM DimCustomer
ORDER BY intervention_priority DESC;



SELECT TOP 10 * FROM vw_Top100Priority
ORDER BY intervention_priority DESC;




/* ------------------------------------------------
   View : vw_CohortRetention
   Business Purpose :
   Pre-aggregates cohort retention data.
   Rows = cohort month, Columns = months since
   acquisition, Values = retention rate %.
   Powers the cohort heatmap in Power BI.
   ------------------------------------------------ */
CREATE VIEW vw_CohortRetention AS
WITH FirstPurchase AS (
    SELECT 
        customer_id,
        DATEFROMPARTS(
            YEAR(MIN(t_dat)), 
            MONTH(MIN(t_dat)), 1
        ) AS cohort_month
    FROM FactTransactions
    GROUP BY customer_id
),
CohortSize AS (
    SELECT 
        cohort_month,
        COUNT(DISTINCT customer_id) AS cohort_size
    FROM FirstPurchase
    GROUP BY cohort_month
),
CohortActivity AS (
    SELECT 
        fp.cohort_month,
        DATEDIFF(MONTH, fp.cohort_month, ft.t_dat) AS months_since_acquisition,
        COUNT(DISTINCT ft.customer_id)              AS active_customers
    FROM FactTransactions ft
    JOIN FirstPurchase fp ON ft.customer_id = fp.customer_id
    GROUP BY 
        fp.cohort_month, 
        DATEDIFF(MONTH, fp.cohort_month, ft.t_dat)
)
SELECT 
    ca.cohort_month,
    cs.cohort_size,
    ca.months_since_acquisition,
    ca.active_customers,
    ROUND(ca.active_customers * 100.0 / cs.cohort_size, 2) AS retention_rate
FROM CohortActivity ca
JOIN CohortSize cs ON ca.cohort_month = cs.cohort_month
WHERE ca.months_since_acquisition BETWEEN 0 AND 12;

 SELECT * FROM vw_CohortRetention