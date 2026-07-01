-- ===============================
-- schema.sql
-- Walmart Data Warehouse Star Schema
-- Clean, error-free version
-- ===============================

-- Create a new database
CREATE DATABASE Walmart_DW_New;
GO

USE Walmart_DW_New;
GO

-- ===============================
-- Drop existing tables if exist (clean start)
-- ===============================
IF OBJECT_ID('Fact_Sales', 'U') IS NOT NULL DROP TABLE Fact_Sales;
IF OBJECT_ID('Dim_Customer', 'U') IS NOT NULL DROP TABLE Dim_Customer;
IF OBJECT_ID('Dim_Product', 'U') IS NOT NULL DROP TABLE Dim_Product;
IF OBJECT_ID('Dim_Date', 'U') IS NOT NULL DROP TABLE Dim_Date;
IF OBJECT_ID('Dim_Store', 'U') IS NOT NULL DROP TABLE Dim_Store;
GO

-- ===============================
-- Dimension Tables
-- ===============================

-- Dim_Customer: Customer demographics
CREATE TABLE Dim_Customer (
    Customer_Key INT IDENTITY(1,1) PRIMARY KEY,
    Customer_ID VARCHAR(50) UNIQUE NOT NULL,
    Gender VARCHAR(10),
    Age INT,
    Occupation VARCHAR(50),
    City_Category VARCHAR(10),
    Stay_In_Current_City_Years VARCHAR(10),
    Marital_Status INT
);
GO

-- Dim_Product: Product info
CREATE TABLE Dim_Product (
    Product_Key INT IDENTITY(1,1) PRIMARY KEY,
    Product_ID VARCHAR(50) UNIQUE NOT NULL,
    Product_Category VARCHAR(100),
    Price DECIMAL(12,2),
    Store_ID VARCHAR(50),
    Supplier_ID VARCHAR(50),
    Store_Name VARCHAR(200),
    Supplier_Name VARCHAR(200)
);
GO

-- Dim_Date: Date dimension
CREATE TABLE Dim_Date (
    Date_Key INT IDENTITY(1,1) PRIMARY KEY,
    Full_Date DATE UNIQUE NOT NULL,
    Day INT,
    Month INT,
    Quarter INT,
    Year INT,
    Day_Of_Week VARCHAR(20),
    Is_Weekend BIT,
    Month_Name VARCHAR(20),
    Season VARCHAR(20)
);
GO

-- Dim_Store: Store info
CREATE TABLE Dim_Store (
    Store_Key INT IDENTITY(1,1) PRIMARY KEY,
    Store_ID VARCHAR(50) UNIQUE NOT NULL,
    Store_Name VARCHAR(200),
    Store_Location VARCHAR(200)
);
GO

-- ===============================
-- Fact Table
-- ===============================

CREATE TABLE Fact_Sales (
    Sale_Key INT IDENTITY(1,1) PRIMARY KEY,
    Customer_Key INT NOT NULL,
    Product_Key INT NOT NULL,
    Date_Key INT NOT NULL,
    Store_Key INT NOT NULL,
    Transaction_ID VARCHAR(50),
    Purchase_Amount DECIMAL(12,2),
    Quantity INT,
    CONSTRAINT FK_Sales_Customer FOREIGN KEY (Customer_Key) REFERENCES Dim_Customer(Customer_Key),
    CONSTRAINT FK_Sales_Product FOREIGN KEY (Product_Key) REFERENCES Dim_Product(Product_Key),
    CONSTRAINT FK_Sales_Date FOREIGN KEY (Date_Key) REFERENCES Dim_Date(Date_Key),
    CONSTRAINT FK_Sales_Store FOREIGN KEY (Store_Key) REFERENCES Dim_Store(Store_Key)
);
GO

-- ===============================
-- Indexes for performance
-- ===============================

CREATE NONCLUSTERED INDEX idx_fact_customer ON Fact_Sales(Customer_Key);
CREATE NONCLUSTERED INDEX idx_fact_product ON Fact_Sales(Product_Key);
CREATE NONCLUSTERED INDEX idx_fact_date ON Fact_Sales(Date_Key);
CREATE NONCLUSTERED INDEX idx_fact_store ON Fact_Sales(Store_Key);

CREATE NONCLUSTERED INDEX idx_dim_customer_id ON Dim_Customer(Customer_ID);
CREATE NONCLUSTERED INDEX idx_dim_product_id ON Dim_Product(Product_ID);
CREATE NONCLUSTERED INDEX idx_dim_date_full ON Dim_Date(Full_Date);
CREATE NONCLUSTERED INDEX idx_dim_store_id ON Dim_Store(Store_ID);
GO

-- ===============================
-- View: Store Quarterly Sales
-- ===============================

IF OBJECT_ID('STORE_QUARTERLY_SALES', 'V') IS NOT NULL DROP VIEW STORE_QUARTERLY_SALES;
GO

CREATE VIEW STORE_QUARTERLY_SALES AS
SELECT 
    ds.Store_Name,
    dd.Year,
    dd.Quarter,
    SUM(fs.Purchase_Amount) AS Total_Sales,
    COUNT(fs.Sale_Key) AS Transaction_Count
FROM Fact_Sales fs
JOIN Dim_Store ds ON fs.Store_Key = ds.Store_Key
JOIN Dim_Date dd ON fs.Date_Key = dd.Date_Key
GROUP BY ds.Store_Name, dd.Year, dd.Quarter;
GO

-- ===============================
-- Success message
-- ===============================
SELECT 'Data Warehouse Star Schema Created Successfully!' AS Status;
GO
SELECT TOP 10 * FROM Fact_Sales;
SELECT TOP 10 * FROM Dim_Product;
SELECT TOP 10 * FROM Dim_Customer;

SELECT * FROM STORE_QUARTERLY_SALES;




