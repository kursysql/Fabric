<a href="https://www.kursyfabric.pl">
<img src="https://kursyfabric.pl/wp-content/uploads/2025/01/kursySQLlogo_fabric_transparent-145x57.png" title="KursyFabric.pl" alt="KursyFabric.pl"></a>

# Fabric Zero-ETL

Materiały do serii **Fabric Zero-ETL** oraz sesji konferencyjnej *„Zero-ETL czy tylko mniej ETL?”*. Trzy podejścia do zasilania danych z Azure SQL Database do Microsoft Fabric – od automatycznej replikacji po procesy sterowane metadanymi.

## Materiały do odcinków

| Odcinek | Zakres |
|---|---|
| [26. Mirroring i Delta Change Data Feed](./fabric26-zeroetl-mirroring/) | Automatyczna replikacja danych do OneLake, synchronizacja zmian i odczyt zmian za pomocą Delta CDF. |
| [27. Copy Job – watermark, CDC i SCD2](./fabric27-zeroetl-copyjob/) | Pełne i przyrostowe kopiowanie, Merge, obsługa DELETE i historia zmian SCD Type 2. |
| [28. Pipelines – Metadata-driven Pipeline](./fabric28-zeroetl-pipeline/) | Jeden Pipeline, siedem tabel, trzy strategie: FULL, WATERMARK i Change Tracking. Delta MERGE, checkpointy, logowanie i wymuszona resynchronizacja. |

## Środowisko

- Azure SQL Database: `AdventureWorks_Mirror` i `AdventureWorks_CDC` – bazy oparte na AdventureWorksLT.
- Microsoft Fabric: `mir_zeroetl` (Mirrored Database), `lh_zeroetl_dest` (Lakehouse) oraz `sql_zeroetl_control` (Fabric SQL Database).

## Podsumowanie

Mirroring automatyzuje replikację, Copy Job upraszcza kopiowanie pełne i przyrostowe, a Pipelines pozwalają samodzielnie sterować logiką zasilania, synchronizacją i monitoringiem.

**Zero-ETL czy tylko mniej ETL? Movement ≠ Data Engineering.**


![Fabric Zero-ETL](zeroetl-porownanie.png)