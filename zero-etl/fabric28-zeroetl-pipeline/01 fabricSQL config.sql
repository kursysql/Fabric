/*
    Fabric Zero-ETL
    CONFIG

    Fabric SQL: sql_zeroetl_control

    Tomasz Libera | MVP Data Platform
    libera@kursysql.pl
    https://www.kursysql.pl
    https://www.youtube.com/c/KursySQL
*/


-- Pełny reset konfiguracji i logów. Wykonuj tylko po zatrzymaniu Pipeline.
-- Skrypt usuwa dotychczasowe checkpointy i historię wykonań.
DROP TABLE IF EXISTS etl.IngestLog;
DROP TABLE IF EXISTS etl.IngestConfig;
DROP PROC IF EXISTS etl.IngestStart;
DROP PROC IF EXISTS etl.IngestSuccess;
DROP PROC IF EXISTS etl.IngestError;
GO


IF SCHEMA_ID(N'etl') IS NULL
    EXEC(N'CREATE SCHEMA etl');
GO

UPDATE etl.IngestConfig
SET ForceFullLoad = 1
WHERE SourceTable = 'Customer';




CREATE TABLE etl.IngestConfig (
    IngestConfigID int IDENTITY(1,1) PRIMARY KEY,
    SourceSchema sysname NOT NULL,
    SourceTable sysname NOT NULL,
    TargetSchema sysname NOT NULL DEFAULT N'pipeline',
    TargetTable sysname NOT NULL,
    KeyColumn sysname NOT NULL,
    LoadType varchar(10) NOT NULL CHECK (LoadType IN ('FULL','WATERMARK','CT')),
    WatermarkColumn sysname NULL,
    LastWatermark datetime2(7) NULL,
    LastCTVersion bigint NULL CHECK (LastCTVersion >= 0),
    IsEnabled bit NOT NULL DEFAULT (1),
    ForceFullLoad bit NOT NULL DEFAULT (0),
    CONSTRAINT UQ_IngestConfig_Target UNIQUE (TargetSchema, TargetTable),
    CONSTRAINT CK_IngestConfig_Mode CHECK (
        (LoadType = 'FULL' AND WatermarkColumn IS NULL AND LastWatermark IS NULL AND LastCTVersion IS NULL)
        OR (LoadType = 'WATERMARK' AND WatermarkColumn IS NOT NULL AND LastCTVersion IS NULL)
        OR (LoadType = 'CT' AND WatermarkColumn IS NULL AND LastWatermark IS NULL))
);



/*
    Konfiguracja tabel źródłowych
*/

INSERT INTO etl.IngestConfig
(
    SourceSchema, SourceTable, TargetSchema, TargetTable,
    KeyColumn, LoadType, WatermarkColumn
)
VALUES
    -- FULL
    ('SalesLT', 'Address',            'pipeline', 'Address',            'AddressID',            'FULL', NULL),
    ('SalesLT', 'ProductDescription', 'pipeline', 'ProductDescription', 'ProductDescriptionID', 'FULL', NULL),

    -- WATERMARK
    ('SalesLT', 'Customer',           'pipeline', 'Customer',           'CustomerID',           'WATERMARK', 'ModifiedDate'),
    ('SalesLT', 'SalesOrderHeader',   'pipeline', 'SalesOrderHeader',   'SalesOrderID',         'WATERMARK', 'ModifiedDate'),

    -- CHANGE TRACKING
    ('SalesLT', 'Product',            'pipeline', 'Product',            'ProductID',            'CT', NULL),
    ('SalesLT', 'ProductCategory',    'pipeline', 'ProductCategory',    'ProductCategoryID',    'CT', NULL),
    ('SalesLT', 'ProductModel',       'pipeline', 'ProductModel',       'ProductModelID',       'CT', NULL);


SELECT * FROM etl.IngestConfig;
GO


SELECT * FROM etl.IngestLog;

CREATE TABLE etl.IngestLog (
    IngestLogID bigint IDENTITY(1,1) PRIMARY KEY,
    PipelineRunID uniqueidentifier NOT NULL,
    IngestConfigID int NOT NULL REFERENCES etl.IngestConfig(IngestConfigID),
    SourceSchema sysname NOT NULL,
    SourceTable sysname NOT NULL,
    TargetSchema sysname NOT NULL,
    TargetTable sysname NOT NULL,
    LoadType varchar(10) NOT NULL,
    EffectiveLoadType varchar(10) NULL,
    StartTime datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
    EndTime datetime2(7) NULL,
    OldWatermark datetime2(7) NULL,
    NewWatermark datetime2(7) NULL,
    OldCTVersion bigint NULL,
    NewCTVersion bigint NULL,
    RowsRead bigint NULL,
    RowsCopied bigint NULL,
    RowsInserted bigint NULL,
    RowsUpdated bigint NULL,
    RowsDeleted bigint NULL,
    RowsUnchanged bigint NULL,
    DeltaVersion bigint NULL,
    Status varchar(12) NOT NULL CHECK (Status IN ('RUNNING','SUCCESS','FAILED')),
    ErrorMessage nvarchar(max) NULL,
    CONSTRAINT UQ_IngestLog_Run UNIQUE (PipelineRunID, IngestConfigID)
);

CREATE UNIQUE INDEX UX_IngestLog_Running ON etl.IngestLog(IngestConfigID) WHERE Status='RUNNING';
GO


/*

    etl.IngestStart

*/


CREATE OR ALTER PROCEDURE etl.IngestStart
    @IngestConfigID int,
    @PipelineRunID uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @ss sysname,@st sysname,@ts sysname,@tt sysname,@key sysname,
            @mode varchar(10),@wm sysname,@oldwm datetime2(7),@oldct bigint,@log bigint,@force bit,@effective varchar(10);
    BEGIN TRY
        BEGIN TRAN;
        SELECT @ss=SourceSchema,@st=SourceTable,@ts=TargetSchema,@tt=TargetTable,
               @key=KeyColumn,@mode=LoadType,@wm=WatermarkColumn,@oldwm=LastWatermark,@oldct=LastCTVersion,@force=ForceFullLoad
        FROM etl.IngestConfig WITH (UPDLOCK,HOLDLOCK)
        WHERE IngestConfigID=@IngestConfigID AND IsEnabled=1;
        IF @mode IS NULL THROW 50001,'Config missing or disabled.',1;
        IF @ts <> N'pipeline' THROW 50002,'Demo writes only to pipeline schema.',1;
        IF @ss<>N'SalesLT' OR EXISTS (SELECT 1 FROM (VALUES (@ss),(@st),(@ts),(@tt),(@key),(COALESCE(@wm,N'Valid'))) x(n) WHERE n COLLATE Latin1_General_100_BIN2 LIKE N'%[^A-Za-z0-9_]%' OR LEN(n)=0 OR n COLLATE Latin1_General_100_BIN2 LIKE N'[0-9]%')
            THROW 50003,'Target name must contain only ASCII letters/digits/underscore.',1;
        SET @effective=CASE WHEN @force=1 OR @mode='FULL'
            OR (@mode='WATERMARK' AND @oldwm IS NULL)
            OR (@mode='CT' AND @oldct IS NULL) THEN 'FULL' ELSE @mode END;
        INSERT etl.IngestLog(PipelineRunID,IngestConfigID,SourceSchema,SourceTable,TargetSchema,TargetTable,LoadType,EffectiveLoadType,OldWatermark,OldCTVersion,Status)
        VALUES (@PipelineRunID,@IngestConfigID,@ss,@st,@ts,@tt,@mode,@effective,@oldwm,@oldct,'RUNNING');
        SET @log=CONVERT(bigint,SCOPE_IDENTITY());
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK;
        THROW;
    END CATCH;
    SELECT @log AS IngestLogID, @effective AS EffectiveLoadType,
           COALESCE(CONVERT(varchar(33),@oldwm,126),'') AS OldWatermark,
           COALESCE(CONVERT(varchar(20),@oldct),'') AS OldCTVersion,
           CONCAT('zeroetl_pipeline/',CONVERT(varchar(36),@PipelineRunID),'/',@log) AS StageFolder;
END;
GO




/*

    etl.IngestSuccess

*/

CREATE OR ALTER PROCEDURE etl.IngestSuccess
    @IngestLogID bigint,
    @ResultJson nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF ISJSON(@ResultJson)<>1 OR @ResultJson IS NULL THROW 50004,'Invalid result JSON.',1;
    DECLARE @read bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.RowsRead')),
            @copied bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.RowsCopied')),
            @ins bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.RowsInserted')),
            @upd bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.RowsUpdated')),
            @del bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.RowsDeleted')),
            @unchanged bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.RowsUnchanged')),
            @version bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.DeltaVersion')),
            @newwm datetime2(7)=TRY_CONVERT(datetime2(7),JSON_VALUE(@ResultJson,'$.NewWatermark'),126),
            @newct bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.NewCTVersion')),
            @effective varchar(10)=JSON_VALUE(@ResultJson,'$.EffectiveLoadType'),
            @jsonlog bigint=TRY_CONVERT(bigint,JSON_VALUE(@ResultJson,'$.IngestLogID'));
    IF @jsonlog IS NULL OR @jsonlog<>@IngestLogID OR @read IS NULL OR @copied IS NULL
        OR @read<0 OR @copied<0 OR @read<>@copied
        OR @effective IS NULL OR @effective NOT IN ('FULL','WATERMARK','CT')
        THROW 50005,'Missing or invalid copy metrics.',1;
    BEGIN TRY
        BEGIN TRAN;
        DECLARE @cfg int,@mode varchar(10),@oldwm datetime2(7),@oldct bigint,@status varchar(12),@expected varchar(10);
        SELECT @cfg=IngestConfigID,@mode=LoadType,@oldwm=OldWatermark,@oldct=OldCTVersion,@status=Status,@expected=EffectiveLoadType
        FROM etl.IngestLog WITH (UPDLOCK,HOLDLOCK) WHERE IngestLogID=@IngestLogID;
        IF @status IS NULL OR @status<>'RUNNING' THROW 50006,'Log is not RUNNING.',1;
        IF @effective='FULL' AND (@ins IS NOT NULL OR @upd IS NOT NULL OR @del IS NOT NULL OR @unchanged IS NOT NULL OR @version IS NOT NULL)
            THROW 50010,'Overwrite has no logical DML metrics.',1;
        IF @effective<>'FULL' AND (@ins IS NULL OR @upd IS NULL OR @del IS NULL OR @unchanged IS NULL OR @version IS NULL
             OR @ins<0 OR @upd<0 OR @del<0 OR @unchanged<0 OR @version<0)
            THROW 50011,'Missing or invalid Delta MERGE metrics.',1;

        IF @expected IS NULL OR @effective<>@expected
            THROW 50007,'Unexpected effective load mode.',1;
        IF (@mode='CT' AND (@newct IS NULL OR @newct<0 OR (@effective<>'FULL' AND @newct<@oldct)))
            OR (@mode='WATERMARK' AND (@newwm IS NULL OR (@effective<>'FULL' AND @newwm<@oldwm)))
            OR (@mode<>'CT' AND @newct IS NOT NULL) OR (@mode<>'WATERMARK' AND @newwm IS NOT NULL)
            THROW 50008,'Invalid checkpoint.',1;
        UPDATE etl.IngestConfig SET LastWatermark=@newwm, LastCTVersion=@newct,
            ForceFullLoad=CASE WHEN @effective='FULL' THEN 0 ELSE ForceFullLoad END
        WHERE IngestConfigID=@cfg AND LoadType=@mode
          AND (LastWatermark=@oldwm OR (LastWatermark IS NULL AND @oldwm IS NULL))
          AND (LastCTVersion=@oldct OR (LastCTVersion IS NULL AND @oldct IS NULL));
        IF @@ROWCOUNT<>1 THROW 50009,'Config/checkpoint changed during ingestion.',1;
        UPDATE etl.IngestLog SET EffectiveLoadType=@effective,EndTime=SYSUTCDATETIME(),
            NewWatermark=@newwm,NewCTVersion=@newct,RowsRead=@read,RowsCopied=@copied,RowsInserted=@ins,RowsUpdated=@upd,
            RowsDeleted=@del,RowsUnchanged=@unchanged,DeltaVersion=@version,Status='SUCCESS'
        WHERE IngestLogID=@IngestLogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO


/*

    etl.IngestError

*/


CREATE OR ALTER PROCEDURE etl.IngestError
    @IngestLogID bigint,
    @ErrorMessage nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE etl.IngestLog SET Status='FAILED',EndTime=SYSUTCDATETIME(),ErrorMessage=@ErrorMessage
    WHERE IngestLogID=@IngestLogID AND Status='RUNNING';
    -- Never move a checkpoint here. Do not overwrite an already committed SUCCESS.
END;
GO
