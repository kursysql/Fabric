/*
    Fabric Zero-ETL
    CLEANUP SOURCE

    Azure SQL: AdventureWorks_CDC

    Tomasz Libera | MVP Data Platform
    libera@kursysql.pl
    https://www.kursysql.pl
    https://www.youtube.com/c/KursySQL
*/

-- Azure SQL Database: AdventureWorks_CDC. Stop pipelines first.
-- Only remove exact demo markers; no identity reseeding, no unrelated rows.
SET XACT_ABORT ON;
BEGIN TRAN;
DELETE SalesLT.SalesOrderHeader WHERE PurchaseOrderNumber IN ('PO-ZPL-A','PO-ZPL-B','PO-ZPL-C');
DELETE SalesLT.Product WHERE ProductNumber IN ('ZPL-A','ZPL-B','ZPL-C');
DELETE SalesLT.Address WHERE AddressLine1 IN (N'ZPL Address A',N'ZPL Address B',N'ZPL Address C');
DELETE SalesLT.Customer WHERE EmailAddress IN ('zeroetl-pl-a@example.invalid','zeroetl-pl-b@example.invalid','zeroetl-pl-c@example.invalid');
COMMIT;
GO
-- Optional, only if not used elsewhere:
-- DROP PROCEDURE IF EXISTS etl.ReadChangeTracking;
-- DROP PROCEDURE IF EXISTS etl.ReadBatch;
-- ALTER TABLE SalesLT.Product DISABLE CHANGE_TRACKING;
-- ALTER TABLE SalesLT.ProductCategory DISABLE CHANGE_TRACKING;
-- ALTER TABLE SalesLT.ProductModel DISABLE CHANGE_TRACKING;
-- Do not disable database-wide CT or snapshot isolation if other tables/apps use them.
-- Do not disable CDC (used in episode 27).
-- Remove SP / connection / Key Vault secret only after checking dependencies.
