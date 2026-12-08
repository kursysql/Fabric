<a href="https://www.kursyfabric.pl"><img src="https://kursyfabric.pl/wp-content/uploads/2025/01/kursySQLlogo_fabric_transparent-145x57.png" title="KursyFabric.pl" alt="KursyFabric.pl"></a>

# Fabric Zero-ETL: Metadata-driven Pipeline

Odcinek 28. Jeden Pipeline, siedem tabel, trzy strategie zasilania: FULL, WATERMARK i Change Tracking. Równoległe przetwarzanie i własne logowanie w Fabric SQL Database.

## 1. Środowisko

| Zasób | Nazwa |
|---|---|
| Azure SQL Database | `AdventureWorks_CDC` |
| Resource Group | `rg-demo-zeroetl` |
| Key Vault | `kv-demo-zeroetl` |
| Referencja Key Vault | `akv-zeroetl` |
| Fabric SQL Database | `sql_zeroetl_control` |
| Lakehouse z obsługą schematów | `lh_zeroetl_dest` |
| Azure SQL connection | `conn_zeroetl_azuresql_pipeline` |
| Fabric SQL connection | istniejące, np. `FabricSql libera` |
| Pipeline | `pl_zeroetl_ingest` |
| Notebook | `nb_zeroetl_merge` |
| Schemat docelowy | `pipeline` |

## 2. Architektura

![Fabric Zero-ETL – architektura](img/pipeline-arch.png)

Pipeline przetwarza aktywne konfiguracje równolegle (maksymalnie cztery iteracje). `StartTable` wyznacza faktyczny tryb zasilania, a Switch kieruje tabelę do odpowiedniej gałęzi. FULL zapisuje dane bezpośrednio do Lakehouse, natomiast WATERMARK i CT wykorzystują staging Parquet oraz wspólny notebook Delta MERGE.

## 3. Konfiguracja tabel

| Schemat | Tabela | Tryb | Klucz | Watermark |
|---|---|---|---|---|
| SalesLT | Address | FULL | AddressID | — |
| SalesLT | ProductDescription | FULL | ProductDescriptionID | — |
| SalesLT | Customer | WATERMARK | CustomerID | ModifiedDate |
| SalesLT | SalesOrderHeader | WATERMARK | SalesOrderID | ModifiedDate |
| SalesLT | Product | CT | ProductID | — |
| SalesLT | ProductCategory | CT | ProductCategoryID | — |
| SalesLT | ProductModel | CT | ProductModelID | — |

Tabele docelowe mają takie same nazwy jak źródłowe i znajdują się w schemacie `pipeline`. Każdy wiersz `etl.IngestConfig` definiuje niezależny proces zasilania.

## 4. Tryby zasilania i checkpointy

![Fabric Zero-ETL – tryby zasilania i checkpointy](img/pipeline-tryby.png)

| Tryb | Odczyt | Zapis | Obsługa usunięć |
|---|---|---|---|
| FULL | Cała tabela | Overwrite | Tak |
| WATERMARK | Zakres dat modyfikacji | Delta MERGE | Nie |
| CT | Zmiany od ostatniej wersji | Delta MERGE | Tak |

Pierwsze zasilenie tabel WATERMARK i CT odbywa się w gałęzi FULL. Checkpoint jest ustalany przed kopiowaniem i zapisywany po sukcesie. Kolejne uruchomienia korzystają ze skonfigurowanej strategii.

**Wymuszenie pełnej resynchronizacji** – bez modyfikowania Pipeline:

```sql
UPDATE etl.IngestConfig
SET ForceFullLoad = 1
WHERE TargetSchema = N'pipeline' AND TargetTable = N'Customer';
```

Po udanym pełnym zasileniu flaga wraca do 0, a tabela ponownie jest zasilana przyrostowo.

## 5. Logowanie

- `etl.IngestConfig` – konfiguracja tabel, strategia zasilania, checkpointy i flaga `ForceFullLoad`.
- `etl.IngestLog` – historia przetwarzania każdej tabeli, status, czas wykonania, liczba odczytanych i zapisanych wierszy oraz statystyki operacji INSERT, UPDATE i DELETE.

```sql
SELECT SourceTable, LoadType, EffectiveLoadType, Status,
       RowsRead, RowsCopied, RowsInserted, RowsUpdated, RowsDeleted,
       StartTime, EndTime
FROM etl.IngestLog
ORDER BY IngestLogID DESC;
```

FULL nie rozróżnia logicznych operacji INSERT, UPDATE i DELETE – ich liczniki pozostają `NULL`. W trybach WATERMARK i CT liczniki dotyczą operacji wykonanych na tabeli docelowej. Checkpoint jest aktualizowany wyłącznie po poprawnym zasileniu.
