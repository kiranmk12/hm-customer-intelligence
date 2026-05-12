CREATE DATABASE hm_customer_intelligence;

USE hm_customer_intelligence;

-- Fix customer_id column type in DimCustomer
ALTER TABLE DimCustomer
ALTER COLUMN customer_id VARCHAR(64);

-- Fix customer_id in FactTransactions
ALTER TABLE FactTransactions
ALTER COLUMN customer_id VARCHAR(64);

-- Fix article_id 
ALTER TABLE FactTransactions
ALTER COLUMN article_id VARCHAR(20);

ALTER TABLE DimProduct
ALTER COLUMN article_id VARCHAR(20);

ALTER TABLE DimCustomer
ALTER COLUMN segment VARCHAR(30);


USE hm_customer_intelligence;

/* ================================================
   INDEX CREATION SCRIPT
   H&M Customer Intelligence Platform
   ================================================
   
   WHY INDEXES?
   FactTransactions has 31 million rows.
   Without indexes SQL Server scans every row for 
   every query - extremely slow.
   Indexes allow SQL Server to jump directly to 
   relevant rows - like a book index.
   
   RULE FOLLOWED:
   1. Load all data first - then create indexes
   2. Indexes slow down writes but speed up reads
   3. Since all loading is done - safe to index now
   ================================================ */

/* ------------------------------------------------
   CLUSTERED INDEXES
   Physically sorts the entire table by this column.
   Each table can have only ONE clustered index.
   Choose the most frequently queried column.
   ------------------------------------------------ */

/* Cluster FactTransactions on date
   Reason : almost every business query filters 
   or groups by time period. Physical date sorting
   means SQL Server reads rows sequentially for 
   date range queries instead of random scanning. */
CREATE CLUSTERED INDEX CIX_FactTransactions_Date
ON FactTransactions(t_dat);

/* Cluster DimCustomer on customer_id
   Reason : primary lookup key for all joins from
   FactTransactions. Physical sorting enables 
   binary search instead of full table scan. */
CREATE CLUSTERED INDEX CIX_DimCustomer_CustomerID
ON DimCustomer(customer_id);

/* Cluster DimProduct on article_id
   Reason : primary lookup key for all product joins.
   105k products sorted by article_id = instant 
   product lookups during joins. */
CREATE CLUSTERED INDEX CIX_DimProduct_ArticleID
ON DimProduct(article_id);

/* ------------------------------------------------
   NON-CLUSTERED INDEXES
   Separate lookup structure pointing to main table.
   Multiple allowed per table.
   Used for frequently filtered or joined columns
   that are not the clustered key.
   ------------------------------------------------ */

/* customer_id in FactTransactions
   Reason : many queries filter transactions by 
   customer. Without this - full 31M row scan to 
   find one customer. With this - direct jump. */
CREATE NONCLUSTERED INDEX IX_FactTransactions_CustomerID
ON FactTransactions(customer_id);

/* article_id in FactTransactions
   Reason : product level queries filter by article.
   Enables fast product performance analysis. */
CREATE NONCLUSTERED INDEX IX_FactTransactions_ArticleID
ON FactTransactions(article_id);

/* year + month composite index
   Reason : almost all analytical queries group by
   year and month together. Composite index resolves
   these groupings without scanning 31M rows. */
CREATE NONCLUSTERED INDEX IX_FactTransactions_YearMonth
ON FactTransactions(year, month);

/* segment in DimCustomer
   Reason : every business query filters customers
   by segment - Champions, At Risk etc.
   Direct jump to segment rows instead of 
   scanning 1.3M customer rows. */
CREATE NONCLUSTERED INDEX IX_DimCustomer_Segment
ON DimCustomer(segment);


----------------------------------------------------------