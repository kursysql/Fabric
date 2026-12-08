/*
    Fabric Zero-ETL
    CONTROL TESTS

    Fabric SQL: sql_zeroetl_control

    Tomasz Libera | MVP Data Platform
    libera@kursysql.pl
    https://www.kursysql.pl
    https://www.youtube.com/c/KursySQL
*/

-- Fabric SQL Database: sql_zeroetl_control. Execute sections individually.
-- A. Inspect state after EVERY run.
SELECT * FROM etl.IngestConfig ORDER BY IngestConfigID;
SELECT PipelineRunID,SourceTable,LoadType,EffectiveLoadType,Status,RowsRead,RowsCopied,RowsInserted,RowsUpdated,RowsDeleted,RowsUnchanged,
       OldWatermark,NewWatermark,OldCTVersion,NewCTVersion,DeltaVersion,StartTime,EndTime,ErrorMessage
FROM etl.IngestLog ORDER BY IngestLogID DESC;
GO




-- B. Optional: add eighth configuration without modifying pipeline.
IF NOT EXISTS (SELECT 1 FROM etl.IngestConfig WHERE TargetSchema=N'pipeline' AND TargetTable=N'Address_watermark')
    INSERT etl.IngestConfig(SourceSchema,SourceTable,TargetTable,KeyColumn,LoadType,WatermarkColumn)
    VALUES(N'SalesLT',N'Address',N'Address_watermark',N'AddressID','WATERMARK',N'ModifiedDate');
ELSE
    UPDATE etl.IngestConfig SET IsEnabled=1 WHERE TargetSchema=N'pipeline' AND TargetTable=N'Address_watermark';
GO
-- STOP: run pipeline and verify Address_watermark first FULL; next run WATERMARK.
-- C. Optional fault injection. Run only when no pipeline run is active.
-- Product must already be initialized (LastCTVersion IS NOT NULL, ForceFullLoad = 0).
UPDATE etl.IngestConfig SET KeyColumn=N'WrongKey' WHERE SourceTable=N'Product' AND TargetSchema=N'pipeline';
SELECT LastCTVersion FROM etl.IngestConfig WHERE SourceTable=N'Product' AND TargetSchema=N'pipeline';
GO
-- STOP: run pipeline. Product fails in CopyChanges; verify FAILED and unchanged LastCTVersion.
-- D. Repair and rerun.
UPDATE etl.IngestConfig SET KeyColumn=N'ProductID' WHERE SourceTable=N'Product' AND TargetSchema=N'pipeline';
GO
-- STOP: rerun and verify SUCCESS.
-- E. OPTIONAL recovery after cancel/crash: never mark RUNNING as failed while work is still executing.
SELECT * FROM etl.IngestLog WHERE Status='RUNNING';
-- Once you verified the run is TERMINAL in Fabric, use its actual ID:
-- EXEC etl.IngestError @IngestLogID=123, @ErrorMessage=N'Manual recovery after confirmed cancellation';
-- F. OPTIONAL CT resync after expired version: next run executes CopyFull.
-- UPDATE etl.IngestConfig SET ForceFullLoad=1 WHERE SourceTable=N'Product' AND TargetSchema=N'pipeline';
-- Do not change configuration during an active run.


-- G. Force full resynchronization of Customer.
-- Execute separately, between pipeline runs.
UPDATE etl.IngestConfig
SET ForceFullLoad = 1
WHERE TargetSchema = N'pipeline' AND TargetTable = N'Customer';
GO
-- STOP: run pipeline, verify EffectiveLoadType=FULL and ForceFullLoad=0.
-- Next run: WATERMARK.
SELECT * FROM etl.IngestConfig WHERE TargetSchema=N'pipeline' AND TargetTable=N'Customer';
GO


-- H. Staging retention: preview the runs eligible for cleanup (read-only).
SELECT CONVERT(varchar(36), PipelineRunID) AS PipelineRunID
FROM etl.IngestLog
GROUP BY PipelineRunID
HAVING SUM(CASE WHEN Status NOT IN ('SUCCESS','FAILED') OR EndTime IS NULL THEN 1 ELSE 0 END) = 0
   AND MAX(EndTime) < DATEADD(DAY, -30, SYSUTCDATETIME());
GO

-- I. Optional StartTable smoke test (ROLLBACK prevents leaving a RUNNING log).
-- DECLARE @PipelineRunID uniqueidentifier = NEWID();
-- BEGIN TRAN;
-- EXEC etl.IngestStart @IngestConfigID=3, @PipelineRunID=@PipelineRunID;
-- ROLLBACK;

