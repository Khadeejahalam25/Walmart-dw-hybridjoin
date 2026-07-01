# Walmart Data Warehouse — HYBRIDJOIN ETL Pipeline

A near-real-time ETL pipeline that implements the **HYBRIDJOIN algorithm** for stream-relation
joins, loading ~550,000 transactional records into a star-schema data warehouse — then supports
20 OLAP analytical queries across customer, product, store, and date dimensions.

## Why HYBRIDJOIN

Traditional ETL joins a stream of new transactions against static "master" reference data
(customers, products) by scanning the master data repeatedly — slow at scale. **HYBRIDJOIN** is
a stream-relation join algorithm designed for near-real-time data warehousing: it keeps a
sliding window of incoming stream tuples in a hash table and queue, then pulls in only the
matching partition of master data from disk as needed — avoiding a full table scan for every
transaction while still handling a continuous stream of new data.

## Architecture

```
transactional_data.csv (stream)  ─┐
                                    ├──▶ HYBRIDJOIN (hash table + FIFO queue) ──▶ SQL Server
customer/product_master_data.csv ─┘         (Python, multithreaded)              Star Schema
                                                                                       │
                                                                                       ▼
                                                                        20 OLAP Analytical Queries
```

### Star schema

- **Dim_Customer** — demographics (gender, age, occupation, city category, marital status)
- **Dim_Product** — category, price, store/supplier links
- **Dim_Date** — full date breakdown (day/month/quarter/year, weekend flag, season)
- **Dim_Store** — store identity and location
- **Fact_Sales** — the fact table joining all four dimensions, with purchase amount and quantity

Indexes are created on all foreign keys and natural keys for query performance, and a
`STORE_QUARTERLY_SALES` view is included for quick reporting.

## How the ETL works (`hybrid_join.py`)

1. **Stream reader thread** continuously reads `transactional_data.csv` into a buffer, simulating
   a live data stream.
2. Stream tuples are loaded into a **hash table** (keyed by Customer_ID) and tracked in a **FIFO
   queue** — this is the core HYBRIDJOIN structure.
3. For the oldest queued key, a **partition of master data is pulled from disk** (customer/product
   CSVs acting as the master relation) and matched against the hash table.
4. Matches are **enriched** (joined with customer/product/date/store info) and inserted into
   `Fact_Sales`, with dimension rows created on first encounter (slowly changing dimension
   pattern) and reused via lookup afterward.
5. Runs multithreaded — the stream reader and the join processor run concurrently.

## OLAP queries (`olap_queries.sql`)

20 analytical queries covering:

- Revenue by weekday/weekend, with monthly drill-down
- Customer demographics and purchase behavior
- Product category performance by occupation
- Quarterly and yearly sales trends (including `ROLLUP` for subtotals)
- Store and supplier revenue contribution
- Seasonal sales patterns and revenue spike detection
- H1 vs H2 comparisons and monthly revenue volatility

## Tech stack

Python · SQL Server · pyodbc · Threading · Star Schema · OLAP

## Evidence it runs

The ETL pipeline processing real transactions from the stream, live:

![HYBRIDJOIN ETL running](screenshots/01_hybridjoin_etl_running.jpeg)
![HYBRIDJOIN ETL running — transaction counts](screenshots/02_hybridjoin_etl_running.jpeg)

## How to run it

**Requirements:** SQL Server 2019+, Python 3.7+, ODBC Driver 17 for SQL Server

```bash
git clone https://github.com/<your-username>/walmart-dw-hybridjoin.git
cd walmart-dw-hybridjoin

pip install -r requirements.txt
```

1. In SQL Server Management Studio (SSMS), run `schema.sql` to create the `Walmart_DW_New`
   database and star schema.
2. Run the ETL:
   ```bash
   python hybrid_join.py
   ```
   You'll be prompted for your server, database name, and authentication method.
3. In SSMS, run `olap_queries.sql` to execute the 20 analytical queries against the populated
   warehouse.

## What I'd improve next

- Parameterize connection details via a config file instead of interactive prompts
- Add proper logging instead of print statements
- Add incremental/idempotent loading (currently assumes a clean run)
- Add unit tests for the HYBRIDJOIN queue/hash table logic

## License

MIT
