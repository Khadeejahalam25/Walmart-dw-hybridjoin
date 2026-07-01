-- ===============================
-- OLAP-Queries.sql
-- Project Data Warehouse Queries (Q1Q20)
-- ===============================

USE Walmart_DW_New;
GO

-- Q1: Top Revenue-Generating Products on Weekdays vs Weekends with Monthly Drill-Down
SELECT
dp.Product_ID, dp.Product_Category,
dd.Year, dd.Month, dd.Day_Of_Week,
CASE WHEN dd.Is_Weekend = 1 THEN 'Weekend' ELSE 'Weekday' END AS Day_Type,
SUM(fs.Purchase_Amount) AS Total_Revenue
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY dp.Product_ID, dp.Product_Category, dd.Year, dd.Month, dd.Day_Of_Week, dd.Is_Weekend
ORDER BY dd.Year, dd.Month, Day_Type DESC, Total_Revenue DESC;
GO

-- Q2: Customer Demographics by Purchase Amount with City Category
SELECT
dc.Gender, dc.Age, dc.City_Category,
SUM(fs.Purchase_Amount) AS Total_Purchase
FROM Fact_Sales fs
JOIN Dim_Customer dc ON fs.Customer_Key = dc.Customer_Key
GROUP BY dc.Gender, dc.Age, dc.City_Category
ORDER BY Total_Purchase DESC;
GO

-- Q3: Product Category Sales by Occupation
SELECT
dp.Product_Category, dc.Occupation,
SUM(fs.Purchase_Amount) AS Total_Sales
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Customer dc ON fs.Customer_Key = dc.Customer_Key
GROUP BY dp.Product_Category, dc.Occupation
ORDER BY dp.Product_Category, Total_Sales DESC;
GO

-- Q4: Total Purchases by Gender and Age Group with Quarterly Trend
SELECT
COALESCE(c.Gender, 'Unknown') AS Gender,
CASE
WHEN c.Age BETWEEN 0 AND 17 THEN '0-17'
WHEN c.Age BETWEEN 18 AND 25 THEN '18-25'
WHEN c.Age BETWEEN 26 AND 35 THEN '26-35'
WHEN c.Age BETWEEN 36 AND 50 THEN '36-50'
ELSE '50+'
END AS Age_Group,
COALESCE(d.Quarter, 0) AS Quarter,
SUM(f.Purchase_Amount) AS Total_Purchases
FROM Fact_Sales f
LEFT JOIN Dim_Customer c ON f.Customer_Key = c.Customer_Key
LEFT JOIN Dim_Date d ON f.Date_Key = d.Date_Key
GROUP BY
COALESCE(c.Gender, 'Unknown'),
CASE
WHEN c.Age BETWEEN 0 AND 17 THEN '0-17'
WHEN c.Age BETWEEN 18 AND 25 THEN '18-25'
WHEN c.Age BETWEEN 26 AND 35 THEN '26-35'
WHEN c.Age BETWEEN 36 AND 50 THEN '36-50'
ELSE '50+'
END,
COALESCE(d.Quarter, 0)
ORDER BY Quarter, Gender, Age_Group;
GO

-- Q5: Top 5 Occupations by Product Category Sales
WITH Occupation_Sales AS (
SELECT
p.Product_Category,
c.Occupation,
SUM(f.Purchase_Amount) AS Total_Sales
FROM Fact_Sales f
INNER JOIN Dim_Product p ON f.Product_Key = p.Product_Key
INNER JOIN Dim_Customer c ON f.Customer_Key = c.Customer_Key
GROUP BY p.Product_Category, c.Occupation
),
Ranked_Occupations AS (
SELECT
Product_Category,
Occupation,
Total_Sales,
ROW_NUMBER() OVER (PARTITION BY Product_Category ORDER BY Total_Sales DESC) AS rn
FROM Occupation_Sales
)
SELECT
Product_Category,
Occupation,
Total_Sales
FROM Ranked_Occupations
WHERE rn <= 5
ORDER BY Product_Category, Total_Sales DESC;
GO

-- Q6: City Category Performance by Marital Status with Monthly Breakdown
SELECT
c.City_Category AS CityCategory,
c.Marital_Status,
dd.Year,
dd.Month,
SUM(fs.Purchase_Amount) AS TotalPurchaseAmount
FROM Fact_Sales fs
JOIN Dim_Customer c ON fs.Customer_Key = c.Customer_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
WHERE dd.Full_Date >= (
SELECT DATEADD(MONTH, -6, MAX(Full_Date)) FROM Dim_Date
)
GROUP BY c.City_Category, c.Marital_Status, dd.Year, dd.Month
ORDER BY dd.Year, dd.Month, c.City_Category, c.Marital_Status;
GO

-- Q7: Average Purchase Amount by Stay Duration and Gender
SELECT
dc.Stay_In_Current_City_Years, dc.Gender,
AVG(fs.Purchase_Amount) AS Avg_Purchase
FROM Fact_Sales fs
JOIN Dim_Customer dc ON fs.Customer_Key = dc.Customer_Key
GROUP BY dc.Stay_In_Current_City_Years, dc.Gender
ORDER BY Avg_Purchase DESC;
GO

-- Q8: Top 5 Revenue-Generating Cities by Product Category
SELECT TOP 5 dc.City_Category, dp.Product_Category, SUM(fs.Purchase_Amount) AS Revenue
FROM Fact_Sales fs
JOIN Dim_Customer dc ON fs.Customer_Key = dc.Customer_Key
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
GROUP BY dc.City_Category, dp.Product_Category
ORDER BY Revenue DESC;
GO

-- Q9: Monthly Sales Growth by Product Category
WITH MonthlySales AS (
SELECT
dp.Product_Category,
dd.Year,
dd.Month,
SUM(fs.Purchase_Amount) AS Total_Sales
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
WHERE dd.Year = (SELECT MAX(Year) FROM Dim_Date)
GROUP BY dp.Product_Category, dd.Year, dd.Month
)
SELECT
a.Product_Category, a.Year, a.Month, a.Total_Sales,
b.Total_Sales AS Prev_Month_Sales,
CASE
WHEN b.Total_Sales IS NULL OR b.Total_Sales = 0 THEN NULL
ELSE ((a.Total_Sales - b.Total_Sales) / b.Total_Sales) * 100
END AS Growth_Percent
FROM MonthlySales a
LEFT JOIN MonthlySales b
ON a.Product_Category = b.Product_Category
AND a.Year = b.Year
AND a.Month = b.Month + 1
ORDER BY a.Product_Category, a.Year, a.Month;
GO

-- Q10: Weekend vs Weekday Sales by Age Group
SELECT
CASE
WHEN dc.Age BETWEEN 0 AND 18 THEN '0-18'
WHEN dc.Age BETWEEN 19 AND 35 THEN '19-35'
WHEN dc.Age BETWEEN 36 AND 50 THEN '36-50'
ELSE '51+'
END AS Age_Group,
CASE WHEN dd.Is_Weekend = 1 THEN 'Weekend' ELSE 'Weekday' END AS Day_Type,
SUM(fs.Purchase_Amount) AS Total_Sales
FROM Fact_Sales fs
JOIN Dim_Customer dc ON fs.Customer_Key = dc.Customer_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY
CASE
WHEN dc.Age BETWEEN 0 AND 18 THEN '0-18'
WHEN dc.Age BETWEEN 19 AND 35 THEN '19-35'
WHEN dc.Age BETWEEN 36 AND 50 THEN '36-50'
ELSE '51+'
END,
dd.Is_Weekend
ORDER BY Age_Group, Day_Type;
GO

-- ===============================
-- Q11: Top 5 Revenue-Generating Products Weekdays vs Weekends
-- ===============================
SELECT Product_ID, Product_Category, Day_Type, Month, Total_Revenue
FROM (
SELECT dp.Product_ID,
dp.Product_Category,
dd.Month,
SUM(fs.Purchase_Amount) AS Total_Revenue,
CASE WHEN dd.Is_Weekend = 1 THEN 'Weekend' ELSE 'Weekday' END AS Day_Type,
ROW_NUMBER() OVER (PARTITION BY dd.Month, CASE WHEN dd.Is_Weekend = 1 THEN 'Weekend' ELSE 'Weekday' END
ORDER BY SUM(fs.Purchase_Amount) DESC) AS rn
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY dp.Product_ID, dp.Product_Category, dd.Month, dd.Is_Weekend
) t
WHERE rn <= 5
ORDER BY Month, Day_Type, Total_Revenue;
GO

-- ===============================
-- Q12: Trend Analysis of Store Revenue Growth Quarterly for 2017
-- ===============================
WITH StoreQuarter AS (
SELECT ds.Store_Name, dd.Year, dd.Quarter, SUM(fs.Purchase_Amount) AS Total_Sales
FROM Fact_Sales fs
JOIN Dim_Store ds ON fs.Store_Key = ds.Store_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
WHERE dd.Year = 2017
GROUP BY ds.Store_Name, dd.Year, dd.Quarter
)
SELECT a.Store_Name, a.Quarter,
((a.Total_Sales - ISNULL(b.Total_Sales,0))/NULLIF(ISNULL(b.Total_Sales,1),0))*100 AS Growth_Percent
FROM StoreQuarter a
LEFT JOIN StoreQuarter b ON a.Store_Name = b.Store_Name AND a.Quarter = b.Quarter+1
ORDER BY Store_Name, Quarter;
GO

-- ===============================
-- Q13: Detailed Supplier Sales Contribution by Store and Product
-- ===============================
SELECT ds.Store_Name, dp.Supplier_Name, dp.Product_ID, SUM(fs.Purchase_Amount) AS Revenue
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Store ds ON fs.Store_Key = ds.Store_Key
GROUP BY ds.Store_Name, dp.Supplier_Name, dp.Product_ID
ORDER BY ds.Store_Name, dp.Supplier_Name, Revenue DESC;
GO

-- ===============================
-- Q14: Seasonal Analysis of Product Sales
-- ===============================
SELECT dp.Product_ID, dd.Season, SUM(fs.Purchase_Amount) AS Total_Sales
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY dp.Product_ID, dd.Season
ORDER BY dp.Product_ID, dd.Season;
GO

-- ===============================
-- Q15: Store-Wise & Supplier-Wise Monthly Revenue Volatility
-- ===============================
WITH RevenueByMonth AS (
SELECT ds.Store_Name, dp.Supplier_Name, dd.Month, SUM(fs.Purchase_Amount) AS Total_Sales
FROM Fact_Sales fs
JOIN Dim_Store ds ON fs.Store_Key = ds.Store_Key
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY ds.Store_Name, dp.Supplier_Name, dd.Month
)
SELECT a.Store_Name, a.Supplier_Name, a.Month,
((a.Total_Sales - ISNULL(b.Total_Sales,0))/NULLIF(ISNULL(b.Total_Sales,1),0))*100 AS Revenue_Volatility
FROM RevenueByMonth a
LEFT JOIN RevenueByMonth b ON a.Store_Name=b.Store_Name AND a.Supplier_Name=b.Supplier_Name AND a.Month=b.Month+1
ORDER BY a.Store_Name, a.Supplier_Name, a.Month;
GO

-- ===============================
-- Q16: Top 5 Products Purchased Together (Simulated Product Affinity)
-- ===============================
WITH ProductPairs AS (
SELECT
dp1.Product_ID AS Product1,
dp2.Product_ID AS Product2,
ROW_NUMBER() OVER (ORDER BY dp1.Product_ID, dp2.Product_ID) AS Pair_Count
FROM Dim_Product dp1
CROSS JOIN Dim_Product dp2
WHERE dp1.Product_Key < dp2.Product_Key
)
SELECT TOP 5 *
FROM ProductPairs
ORDER BY Pair_Count DESC;
GO

-- ===============================
-- Q17: Yearly Revenue Trends by Store, Supplier, Product with ROLLUP
-- ===============================
SELECT ds.Store_Name, dp.Supplier_Name, dp.Product_ID, dd.Year, SUM(fs.Purchase_Amount) AS Revenue
FROM Fact_Sales fs
JOIN Dim_Store ds ON fs.Store_Key = ds.Store_Key
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY ROLLUP(ds.Store_Name, dp.Supplier_Name, dp.Product_ID, dd.Year)
ORDER BY ds.Store_Name, dp.Supplier_Name, dp.Product_ID, dd.Year;
GO

-- ===============================
-- Q18: Revenue & Volume Analysis H1 vs H2
-- ===============================
SELECT dp.Product_ID, dd.Year,
SUM(CASE WHEN dd.Month BETWEEN 1 AND 6 THEN fs.Purchase_Amount ELSE 0 END) AS Revenue_H1,
SUM(CASE WHEN dd.Month BETWEEN 7 AND 12 THEN fs.Purchase_Amount ELSE 0 END) AS Revenue_H2,
SUM(fs.Purchase_Amount) AS Revenue_Yearly,
SUM(CASE WHEN dd.Month BETWEEN 1 AND 6 THEN fs.Quantity ELSE 0 END) AS Qty_H1,
SUM(CASE WHEN dd.Month BETWEEN 7 AND 12 THEN fs.Quantity ELSE 0 END) AS Qty_H2,
SUM(fs.Quantity) AS Qty_Yearly
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY dp.Product_ID, dd.Year
ORDER BY dp.Product_ID;
GO

-- ===============================
-- Q19: Identify High Revenue Spikes and Outliers
-- ===============================
WITH DailyAvg AS (
SELECT dp.Product_ID, dd.Full_Date, SUM(fs.Purchase_Amount) AS Daily_Sales,
AVG(SUM(fs.Purchase_Amount)) OVER (PARTITION BY dp.Product_ID) AS Avg_Sales
FROM Fact_Sales fs
JOIN Dim_Product dp ON fs.Product_Key = dp.Product_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY dp.Product_ID, dd.Full_Date
)
SELECT Product_ID, Full_Date, Daily_Sales, Avg_Sales,
CASE WHEN Daily_Sales > 2*Avg_Sales THEN 'Spike' ELSE 'Normal' END AS Status
FROM DailyAvg
ORDER BY Product_ID, Full_Date;
GO

-- ===============================
-- Q20: Create a View STORE_QUARTERLY_SALES for Optimized Sales Analysis
-- ===============================
IF OBJECT_ID('STORE_QUARTERLY_SALES', 'V') IS NOT NULL
DROP VIEW STORE_QUARTERLY_SALES;
GO

CREATE VIEW STORE_QUARTERLY_SALES AS
SELECT
ds.Store_Name,
dd.Year,
dd.Quarter,
SUM(fs.Purchase_Amount) AS Total_Quarterly_Sales,
COUNT(fs.Sale_Key) AS Transaction_Count
FROM Fact_Sales fs
JOIN Dim_Store ds ON fs.Store_Key = ds.Store_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY ds.Store_Name, dd.Year, dd.Quarter;
GO

SELECT *
FROM STORE_QUARTERLY_SALES
ORDER BY Store_Name, Year, Quarter;

-- Q20 example: Create or replace STORE_QUARTERLY_SALES view
IF OBJECT_ID('STORE_QUARTERLY_SALES', 'V') IS NOT NULL
DROP VIEW STORE_QUARTERLY_SALES;
GO

CREATE VIEW STORE_QUARTERLY_SALES AS
SELECT
ds.Store_Name,
dd.Year,
dd.Quarter,
SUM(fs.Purchase_Amount) AS Total_Quarterly_Sales,
COUNT(fs.Sale_Key) AS Transaction_Count
FROM Fact_Sales fs
JOIN Dim_Store ds ON fs.Store_Key = ds.Store_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY ds.Store_Name, dd.Year, dd.Quarter;
GO

