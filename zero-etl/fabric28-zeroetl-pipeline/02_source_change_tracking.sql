/*
    Fabric Zero-ETL
    CHANGE TRACKING

    Azure SQL: AdventureWorks_CDC

    Tomasz Libera | MVP Data Platform
    libera@kursysql.pl
    https://www.kursysql.pl
    https://www.youtube.com/c/KursySQL
*/








IF USER_ID(N'sp-zeroetl-pipeline') IS NULL
    CREATE USER [sp-zeroetl-pipeline] FOR LOGIN [sp-zeroetl-pipeline];
GRANT SELECT ON SCHEMA::SalesLT TO [sp-zeroetl-pipeline];







ALTER DATABASE AdventureWorks_CDC SET ALLOW_SNAPSHOT_ISOLATION ON;
GO


IF NOT EXISTS (SELECT 1 FROM sys.change_tracking_databases WHERE database_id=DB_ID())
    ALTER DATABASE AdventureWorks_CDC SET CHANGE_TRACKING=ON (CHANGE_RETENTION=7 DAYS,AUTO_CLEANUP=ON);
GO


IF NOT EXISTS (SELECT 1 FROM sys.change_tracking_tables WHERE object_id=OBJECT_ID(N'SalesLT.Product'))
    ALTER TABLE SalesLT.Product ENABLE CHANGE_TRACKING WITH (TRACK_COLUMNS_UPDATED=OFF);
GO
IF NOT EXISTS (SELECT 1 FROM sys.change_tracking_tables WHERE object_id=OBJECT_ID(N'SalesLT.ProductCategory'))
    ALTER TABLE SalesLT.ProductCategory ENABLE CHANGE_TRACKING WITH (TRACK_COLUMNS_UPDATED=OFF);
GO
IF NOT EXISTS (SELECT 1 FROM sys.change_tracking_tables WHERE object_id=OBJECT_ID(N'SalesLT.ProductModel'))
    ALTER TABLE SalesLT.ProductModel ENABLE CHANGE_TRACKING WITH (TRACK_COLUMNS_UPDATED=OFF);
GO




GRANT VIEW CHANGE TRACKING ON OBJECT::SalesLT.Product TO [sp-zeroetl-pipeline];
GRANT VIEW CHANGE TRACKING ON OBJECT::SalesLT.ProductCategory TO [sp-zeroetl-pipeline];
GRANT VIEW CHANGE TRACKING ON OBJECT::SalesLT.ProductModel TO [sp-zeroetl-pipeline];
GO


SELECT snapshot_isolation_state_desc, *
FROM sys.databases 


SELECT * 
FROM sys.change_tracking_databases WHERE database_id=DB_ID();

SELECT OBJECT_SCHEMA_NAME(object_id) AS SchemaName,OBJECT_NAME(object_id) AS TableName,* 
FROM sys.change_tracking_tables;


SELECT CHANGE_TRACKING_CURRENT_VERSION() AS CurrentVersion,
       CHANGE_TRACKING_MIN_VALID_VERSION(OBJECT_ID(N'SalesLT.Product')) AS MinValidVersion;
GO
