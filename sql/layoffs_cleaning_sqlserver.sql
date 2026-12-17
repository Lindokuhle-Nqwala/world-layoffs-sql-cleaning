/* ============================================================
   SQL PROJECT - WORLD LAYOFFS (SQL Server version)

   PART A - Import the CSV and convert the data types
   PART B - Clean the data (steps 0 to 4)

   HOW TO USE: highlight one block at a time and press F5, so
   you can see what each step does.

   TABLES
     dbo.layoffs_raw      the CSV exactly as imported, all text
     dbo.layoffs          same rows, correct data types
     dbo.layoffs_staging  the working copy that gets cleaned
   ============================================================ */


/* ============================================================
   PART A - IMPORT
   ============================================================ */

/* ------------------------------------------------------------
   A1. CREATE THE DATABASE
   Does nothing if it already exists.
   ------------------------------------------------------------ */

IF DB_ID('World Layoffs') IS NULL
    CREATE DATABASE [World Layoffs];
GO

USE [World Layoffs];
GO


/* ------------------------------------------------------------
   A2. IMPORT THE CSV (done with the SSMS wizard, not code)

   1. Right-click the World Layoffs database
      > Tasks > Import Flat File
   2. Choose the CSV and name the table: layoffs_raw
   3. On Modify Columns, set EVERY column to nvarchar(255)
      and tick Allow Nulls for all of them
   4. Next > Finish

   WHY ALL TEXT? The first import failed with "Input string was
   not in a correct format". The wizard had guessed that a column
   held numbers, then met a value that was not a number (most
   likely the word NULL). Text columns accept anything, so the
   import works and the types are fixed in A3.
   ------------------------------------------------------------ */

-- Check the import
SELECT COUNT(*) AS raw_rows FROM dbo.layoffs_raw;
SELECT TOP 20 * FROM dbo.layoffs_raw;
GO


/* ------------------------------------------------------------
   A3. CONVERT THE DATA TYPES: layoffs_raw -> layoffs

   WHY THE CASTs? The columns were imported as "text", an old
   type that cannot be compared with = or NULLIF (error Msg 402).
   CAST changes them to nvarchar(255) first.

   NULLIF      turns the word 'NULL' (or a blank) into a real NULL
   TRY_CONVERT changes the type, or gives NULL if it cannot
   101         means the date is written month/day/year
   ------------------------------------------------------------ */

DROP TABLE IF EXISTS dbo.layoffs;
GO

WITH src AS (
    SELECT
        CAST(company AS nvarchar(255))               AS company,
        CAST(location AS nvarchar(255))              AS location,
        CAST(industry AS nvarchar(255))              AS industry,
        CAST(total_laid_off AS nvarchar(255))        AS total_laid_off,
        CAST(percentage_laid_off AS nvarchar(255))   AS percentage_laid_off,
        CAST([date] AS nvarchar(255))                AS [date],
        CAST(stage AS nvarchar(255))                 AS stage,
        CAST(country AS nvarchar(255))               AS country,
        CAST(funds_raised_millions AS nvarchar(255)) AS funds_raised_millions
    FROM dbo.layoffs_raw
)
SELECT
    NULLIF(company, 'NULL')   AS company,
    NULLIF(location, 'NULL')  AS location,
    NULLIF(industry, 'NULL')  AS industry,
    TRY_CONVERT(int, TRY_CONVERT(decimal(18,2), total_laid_off)) AS total_laid_off,
    TRY_CONVERT(decimal(6,4), percentage_laid_off)               AS percentage_laid_off,
    -- NULLIF stops a blank date from becoming 1900-01-01
    TRY_CONVERT(date, NULLIF([date], ''), 101)                   AS [date],
    NULLIF(stage, 'NULL')     AS stage,
    NULLIF(country, 'NULL')   AS country,
    TRY_CONVERT(decimal(18,2), funds_raised_millions)            AS funds_raised_millions
INTO dbo.layoffs
FROM src;
GO

-- Check: raw_rows and clean_rows must match, and rows_with_date
-- should be almost the same
SELECT
    (SELECT COUNT(*) FROM dbo.layoffs_raw) AS raw_rows,
    COUNT(*)              AS clean_rows,
    COUNT([date])         AS rows_with_date,
    COUNT(total_laid_off) AS rows_with_total
FROM dbo.layoffs;

SELECT TOP 20 * FROM dbo.layoffs;
GO


/* ============================================================
   PART B - CLEANING
   ============================================================ */

/* ------------------------------------------------------------
   0. STAGING TABLE - the copy we clean
   MySQL: CREATE TABLE ... LIKE, then INSERT ... SELECT
   ------------------------------------------------------------ */

DROP TABLE IF EXISTS dbo.layoffs_staging;
GO

SELECT *
INTO dbo.layoffs_staging
FROM dbo.layoffs;
GO


/* ------------------------------------------------------------
   1. REMOVE DUPLICATES
   ------------------------------------------------------------ */

-- First try: comparing only a few columns
SELECT *
FROM (
    SELECT company, industry, total_laid_off, [date],
        ROW_NUMBER() OVER (
            PARTITION BY company, industry, total_laid_off, [date]
            ORDER BY company
        ) AS row_num
    FROM dbo.layoffs_staging
) AS duplicates
WHERE row_num > 1;

-- Oda shows up above, but its rows are genuinely different
SELECT *
FROM dbo.layoffs_staging
WHERE company = 'Oda';

-- Real duplicates: EVERY column must match
SELECT *
FROM (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY company, location, industry, total_laid_off,
                         percentage_laid_off, [date], stage, country,
                         funds_raised_millions
            ORDER BY company
        ) AS row_num
    FROM dbo.layoffs_staging
) AS duplicates
WHERE row_num > 1;
GO

-- Delete them. SQL Server can delete through a CTE, so the
-- tutorial's layoffs_staging2 table is not needed.
WITH duplicates AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY company, location, industry, total_laid_off,
                         percentage_laid_off, [date], stage, country,
                         funds_raised_millions
            ORDER BY company
        ) AS row_num
    FROM dbo.layoffs_staging
)
DELETE FROM duplicates
WHERE row_num > 1;
GO

-- Check: run the "Real duplicates" query again. It should return 0 rows.


/* ------------------------------------------------------------
   2. STANDARDIZE THE DATA
   ------------------------------------------------------------ */

-- 2a. Missing industries
SELECT DISTINCT industry
FROM dbo.layoffs_staging
ORDER BY industry;

SELECT *
FROM dbo.layoffs_staging
WHERE industry IS NULL OR industry = ''
ORDER BY company;

SELECT * FROM dbo.layoffs_staging WHERE company LIKE 'Bally%';
SELECT * FROM dbo.layoffs_staging WHERE company LIKE 'airbnb%';

-- Turn blanks into real NULLs
UPDATE dbo.layoffs_staging
SET industry = NULL
WHERE industry = '';

-- Fill each gap from another row for the same company
-- MySQL: UPDATE t1 JOIN t2 ... SET
UPDATE t1
SET t1.industry = t2.industry
FROM dbo.layoffs_staging AS t1
JOIN dbo.layoffs_staging AS t2
    ON t1.company = t2.company
WHERE t1.industry IS NULL
  AND t2.industry IS NOT NULL;

-- Check: the tutorial is left with only Bally's here
SELECT *
FROM dbo.layoffs_staging
WHERE industry IS NULL;
GO

-- 2b. Crypto has several spellings
UPDATE dbo.layoffs_staging
SET industry = 'Crypto'
WHERE industry IN ('Crypto Currency', 'CryptoCurrency');

SELECT DISTINCT industry
FROM dbo.layoffs_staging
ORDER BY industry;
GO

-- 2c. "United States" and "United States."
SELECT DISTINCT country
FROM dbo.layoffs_staging
ORDER BY country;

UPDATE dbo.layoffs_staging
SET country = LEFT(country, LEN(country) - 1)
WHERE country LIKE '%.';

SELECT DISTINCT country
FROM dbo.layoffs_staging
ORDER BY country;
GO

-- 2d. Dates
-- The tutorial uses STR_TO_DATE and MODIFY COLUMN here. Ours were
-- already converted in step A3, so we only check.
SELECT COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'dbo'
  AND TABLE_NAME = 'layoffs_staging';

SELECT MIN([date]) AS first_date, MAX([date]) AS last_date
FROM dbo.layoffs_staging;

GO


/* ------------------------------------------------------------
   3. LOOK AT THE NULL VALUES
   This step is a decision, not a change. We look at the NULLs
   and leave them alone, because here NULL means "unknown":
     - replacing them with 0 would say nobody was laid off,
       and would pull averages down
     - SUM and AVG skip NULLs, so totals still work
   ------------------------------------------------------------ */

-- How many NULLs are in each number column?
SELECT
    COUNT(*)                                AS all_rows,
    COUNT(*) - COUNT(total_laid_off)        AS null_total_laid_off,
    COUNT(*) - COUNT(percentage_laid_off)   AS null_percentage_laid_off,
    COUNT(*) - COUNT(funds_raised_millions) AS null_funds_raised
FROM dbo.layoffs_staging;
GO


/* ------------------------------------------------------------
   4. REMOVE ROWS WE CANNOT USE
   No layoff number AND no percentage = nothing to analyse
   ------------------------------------------------------------ */

SELECT *
FROM dbo.layoffs_staging
WHERE total_laid_off IS NULL
  AND percentage_laid_off IS NULL;

DELETE FROM dbo.layoffs_staging
WHERE total_laid_off IS NULL
  AND percentage_laid_off IS NULL;
GO

-- The tutorial drops row_num here. We never added it, so skip that.


/* ------------------------------------------------------------
   FINAL RESULT
   ------------------------------------------------------------ */

SELECT
    (SELECT COUNT(*) FROM dbo.layoffs)         AS rows_before,
    (SELECT COUNT(*) FROM dbo.layoffs_staging) AS rows_after;

SELECT *
FROM dbo.layoffs_staging
ORDER BY company, [date];
GO
