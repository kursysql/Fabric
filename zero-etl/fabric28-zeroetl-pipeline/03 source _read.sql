/*
    Fabric Zero-ETL
    READ CHANGE TRACKING

    Azure SQL: AdventureWorks_CDC

    Tomasz Libera | MVP Data Platform
    libera@kursysql.pl
    https://www.kursysql.pl
    https://www.youtube.com/c/KursySQL
*/


-- Run in Azure SQL Database: AdventureWorks_CDC.
-- CT only: FULL initialization is handled by CopyFull in Pipeline.
-- One snapshot transaction, one result set. A marker row ('M') transports the exact checkpoint even if no data changed.

IF SCHEMA_ID(N'etl') IS NULL
    EXEC(N'CREATE SCHEMA etl');
GO

CREATE OR ALTER PROCEDURE etl.ReadChangeTracking
    @SourceSchema sysname,@SourceTable sysname,@KeyColumn sysname,@LastCTVersion bigint
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT<>0 THROW 50100,'Call without an outer transaction.',1;
    IF @SourceSchema<>N'SalesLT'
        THROW 50101,'Demo allows SalesLT tables only.',1;
    DECLARE @obj nvarchar(517)=QUOTENAME(@SourceSchema)+N'.'+QUOTENAME(@SourceTable),
            @id int,@pk sysname,@pkcount int,@nullcols nvarchar(max),@ctcols nvarchar(max),
            @sql nvarchar(max),@newct bigint,@minct bigint,@effective varchar(10);
    SET @id=OBJECT_ID(@obj,N'U');
    IF @id IS NULL THROW 50102,'Source table not found.',1;
    SELECT @pkcount=COUNT(*),@pk=MAX(c.name)
    FROM sys.indexes i JOIN sys.index_columns ic ON i.object_id=ic.object_id AND i.index_id=ic.index_id
    JOIN sys.columns c ON c.object_id=ic.object_id AND c.column_id=ic.column_id
    WHERE i.object_id=@id AND i.is_primary_key=1 AND ic.key_ordinal>0;
    IF @pkcount<>1 OR @pk<>@KeyColumn OR @KeyColumn IS NULL THROW 50103,'Demo requires exactly one PK column matching config.',1;
    IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id=@id AND (is_hidden=1 OR name COLLATE Latin1_General_100_CI_AS LIKE N'[_]etl[_]%' OR system_type_id IN (34,35,99,98,189,240)))
        THROW 50104,'Unsupported source type or reserved _etl_ column. Demo is not a generic schema migration tool.',1;
    SELECT @nullcols=STRING_AGG(CONVERT(nvarchar(max),N'NULL AS '+QUOTENAME(name)),N',') WITHIN GROUP (ORDER BY column_id),
           @ctcols=STRING_AGG(CONVERT(nvarchar(max),CASE WHEN name=@KeyColumn THEN N'ct.'+QUOTENAME(name) WHEN system_type_id=241 THEN N'CONVERT(nvarchar(max),p.'+QUOTENAME(name)+N') AS '+QUOTENAME(name) ELSE N'p.'+QUOTENAME(name) END),N',') WITHIN GROUP (ORDER BY column_id)
    FROM sys.columns WHERE object_id=@id;
    IF @LastCTVersion IS NULL THROW 50105,'CT requires a checkpoint. Initialize via FULL branch.',1;
    SET @effective='CT';
    BEGIN TRY
        SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
        BEGIN TRAN;
        SET @minct=CHANGE_TRACKING_MIN_VALID_VERSION(@id);
        SET @newct=CHANGE_TRACKING_CURRENT_VERSION();
        IF @minct IS NULL OR @newct IS NULL THROW 50106,'Change Tracking not enabled or no permissions.',1;
        IF @LastCTVersion<@minct OR @LastCTVersion>@newct
            THROW 50107,'CT checkpoint invalid/expired. Explicit full resync required.',1;
        -- The marker carries strings (avoids precision loss in JSON/Spark timestamp conversions).
        DECLARE @dataMeta nvarchar(max)=N', CAST(NULL AS varchar(10)) AS _etl_mode, CAST(NULL AS varchar(33)) AS _etl_watermark, CAST(NULL AS varchar(20)) AS _etl_ct_version';
        SET @sql=N'SELECT '+@ctcols+N', CONVERT(char(1),ct.SYS_CHANGE_OPERATION) AS _etl_op'+@dataMeta+
                N' FROM CHANGETABLE(CHANGES '+@obj+N',@oldct) AS ct LEFT JOIN '+@obj+N' AS p ON p.'+QUOTENAME(@KeyColumn)+N'=ct.'+QUOTENAME(@KeyColumn)+N' WHERE ct.SYS_CHANGE_VERSION<=@newct';
        SET @sql+=N' UNION ALL SELECT '+@nullcols+N', CAST(''M'' AS char(1)), CONVERT(varchar(10),@effective), CAST(NULL AS varchar(33)), CONVERT(varchar(20),@newct);';
        EXEC sys.sp_executesql @sql,
            N'@oldct bigint,@newct bigint,@effective varchar(10)',
            @oldct=@LastCTVersion,@newct=@newct,@effective=@effective;
        COMMIT;
        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK;
        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
        THROW;
    END CATCH;
END;
GO


-- Smoke tests (one metadata marker row per call).
DECLARE @ct bigint=CHANGE_TRACKING_CURRENT_VERSION();
EXEC etl.ReadChangeTracking 
    @SourceSchema = 'SalesLT', 
    @SourceTable = N'Product', 
    @KeyColumn = N'ProductID', 
    @LastCTVersion = @ct;


EXEC etl.ReadChangeTracking 
    @SourceSchema = 'SalesLT', 
    @SourceTable = N'ProductCategory', 
    @KeyColumn = N'ProductCategoryID', 
    @LastCTVersion = @ct;

EXEC etl.ReadChangeTracking 
    @SourceSchema = 'SalesLT', 
    @SourceTable = N'ProductModel', 
    @KeyColumn = N'ProductModelID', 
    @LastCTVersion = @ct;

GO


GRANT EXECUTE ON OBJECT::etl.ReadChangeTracking TO [sp-zeroetl-pipeline];
GO
