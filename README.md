# World Layoffs: Data Cleaning in SQL Server

Importing and cleaning a dataset of company layoffs using T-SQL in SQL Server Management Studio (SSMS).

The project is based on Alex the Analyst's MySQL data cleaning tutorial. I didn't have a MySQL server, so I rewrote it for SQL Server and added the import and data type conversion steps. It runs on SQL Server 2025 (version 17).

## Data

Source: [Layoffs dataset on Kaggle](https://www.kaggle.com/datasets/swaptr/layoffs-2022)

Columns used: `company`, `location`, `industry`, `total_laid_off`, `percentage_laid_off`, `date`, `stage`, `country`, `funds_raised_millions`

The CSV is not included in this repository.

## Tables

| Table | Purpose |
|---|---|
| `dbo.layoffs_raw` | The CSV exactly as imported, all text. Never changed. |
| `dbo.layoffs` | The same rows with correct data types |
| `dbo.layoffs_staging` | The working copy that gets cleaned |

## Steps

Everything is in [`sql/layoffs_cleaning_sqlserver.sql`](sql/layoffs_cleaning_sqlserver.sql).

**Part A: Import**

1. Create the `World Layoffs` database.
2. Import the CSV as text with the SSMS Import Flat File wizard.
3. Convert the columns to `int`, `decimal` and `date`.

**Part B: Cleaning**

0. Create a staging table.
1. Remove duplicates with `ROW_NUMBER()` and a CTE.
2. Standardise the data: fill in missing industries, merge the Crypto spellings, and fix `United States.`
3. Review the NULL values. They are kept, because they mean "unknown".
4. Remove rows with neither a layoff count nor a percentage.

## How to run it

You need SQL Server 2016 or later, and SSMS.

1. Download the CSV from Kaggle.
2. Open the script in SSMS and run step A1.
3. Follow the wizard notes in step A2, naming the table `layoffs_raw`.
4. Run the rest one block at a time, checking each result.

## Results

Step A3 run in SSMS:

| raw_rows | clean_rows | rows_with_date | rows_with_total |
|---|---|---|---|
| 2361 | 2361 | 2360 | 1621 |

All 2,361 imported rows came through the type conversion. One row has no date and 740 rows have no `total_laid_off`. Those stay NULL instead of being set to 0 (see step 3 of the script).

![Step A3 results in SSMS](images/a3_type_conversion_results.png)

## Problems and fixes

| Problem | Cause | Fix |
|---|---|---|
| Import failed: `Input string was not in a correct format` | The wizard treated a column as numeric, but it held a value that was not a number | Import every column as text, then convert |
| Msg 402: `text and varchar are incompatible in the equal to operator` | The columns were imported as the old `text` type | `CAST` to `nvarchar(255)` first |
| Blank dates could turn into `1900-01-01` | SQL Server converts an empty string to its default date | `NULLIF([date], '')` before converting |

## MySQL to SQL Server

| MySQL | SQL Server |
|---|---|
| `` `date` `` | `[date]` |
| `CREATE TABLE ... LIKE` + `INSERT` | `SELECT * INTO` |
| `STR_TO_DATE(date, '%m/%d/%Y')` | `TRY_CONVERT(date, [date], 101)` |
| `UPDATE t1 JOIN t2 ... SET` | `UPDATE t1 SET ... FROM ... JOIN` |
| `ROW_NUMBER()` with no `ORDER BY` | `ORDER BY` is required |
| Second staging table to delete duplicates | `DELETE` directly through the CTE |
