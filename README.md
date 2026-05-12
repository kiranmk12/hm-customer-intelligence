# H&M Customer Intelligence Platform

## Business Problem
Retail companies lose millions in revenue annually through customer churn. 
H&M needed a systematic way to identify which customers are at risk of leaving, 
what they are worth, and where to focus retention budget for maximum ROI.

## Solution
An end-to-end customer intelligence platform that combines RFM segmentation, 
CLV modeling, and churn prediction to give the business a clear, actionable 
view of every customer — ranked by value and risk.

## Key Business Results
- 31.7 million transactions analyzed across 1.3 million customers
- 8 customer segments identified with distinct retention strategies
- 137 million SEK revenue identified as at risk from churning customers
- XGBoost churn model achieving 90% accuracy and 0.96 AUC
- Champions segment (25% of customers) drives 67% of total revenue
- Retention simulator shows 633% ROI targeting Champion segment

## Project Architecture

## Tech Stack
| Tool | Purpose |
|---|---|
| Python (pandas, sklearn, xgboost, shap) | Data cleaning, RFM, CLV, Churn ML |
| SQL Server | Star schema, window functions, stored procedures |
| Power BI | 5 page executive dashboard |
| Excel | Retention intervention simulator |

## Project Structure


## Dashboard Screenshots

### Executive Overview
![Executive Overview](powerbi/screenshots/01_executive_overview.png)

### Churn Analysis
![Churn Analysis](powerbi/screenshots/03_churn_analysis.png)

### Customer Segmentation
![Customer Segmentation](powerbi/screenshots/02_customer_segmentation.png)

### Cohort Retention
![Cohort Retention](powerbi/screenshots/04_cohort_retention.png)

### Product Intelligence
![Product Intelligence](powerbi/screenshots/05_product_intelligence.png)

## Notebooks walkthrough

### Notebook 01 — EDA and Data Cleaning
Loaded 31.7M transactions, 1.3M customers, 105K products.
Identified and fixed price scaling issue. Built master analytical table.

### Notebook 02 — RFM Segmentation
Scored all 1.3M customers on Recency, Frequency and Monetary dimensions.
Segmented into 8 business meaningful groups.

### Notebook 03 — CLV Modeling
Built two layer CLV model — formula based and XGBoost regression.
Predicted 12 month revenue per customer using time based train/test split.

### Notebook 04 — Churn Prediction
Defined churn behaviorally — no purchase in 180 days.
Trained Logistic Regression, Random Forest and XGBoost.
XGBoost achieved 90% accuracy and 0.96 AUC.
SHAP explainability shows frequency and monetary as top churn drivers.

### Notebook 05 — SQL Analysis
Loaded all data into SQL Server. Designed star schema structure
with FactTransactions, DimCustomer and DimProduct tables.
Created clustered and non-clustered indexes for query optimization.
Built analytical queries, stored procedure and views.
## SQL Highlights
- Cohort retention analysis using CTEs and window functions
- Weekly churn report stored procedure with dynamic parameters
- Customer ranking using RANK() and NTILE() window functions
- Product affinity analysis using PARTITION BY segment

## Dataset
- Name: H&M Personalized Fashion Recommendations
- Source: Kaggle Competition
- Link: kaggle.com/competitions/h-and-m-personalized-fashion-recommendations
- Period: September 2018 — September 2020
- Scale: 31M transactions, 1.3M customers, 105K products
- License: Non-commercial use

## Author
**Kiran MK**
- LinkedIn: linkedin.com/in/kiran-mk-data
- GitHub: github.com/kiranmk12