/*
    Fabric Zero-ETL
    CLEANUP CONTROL

    Fabric SQL: sql_zeroetl_control

    Tomasz Libera | MVP Data Platform
    libera@kursysql.pl
    https://www.kursysql.pl
    https://www.youtube.com/c/KursySQL
*/

-- Fabric SQL Database: sql_zeroetl_control. Stop all runs and export logs if needed.
-- Deliberately opt-in: uncomment after checking these tables are exclusive to the demo.
-- DROP PROCEDURE IF EXISTS etl.IngestError;
-- DROP PROCEDURE IF EXISTS etl.IngestSuccess;
-- DROP PROCEDURE IF EXISTS etl.IngestStart;
-- DROP TABLE IF EXISTS etl.IngestLog;
-- DROP TABLE IF EXISTS etl.IngestConfig;
-- Keep database and etl schema; other objects may depend on them.
