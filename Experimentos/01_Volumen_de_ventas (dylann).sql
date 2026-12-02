USE [plazaveasimulacionbi];
GO
SET NOCOUNT ON;

DROP TABLE IF EXISTS #Datos;
DROP TABLE IF EXISTS #Muestra;
DROP TABLE IF EXISTS #Totales;
DROP TABLE IF EXISTS #Mediciones;

-- Un mismo ticket siempre queda en el mismo grupo.
SELECT id_venta, id_sucursal, cantidad, venta_neta
INTO #Datos
FROM dw.FactVentas;
IF NOT EXISTS (SELECT 1 FROM #Datos)
    THROW 52001, N'FactVentas está vacía. Carga el modelo estrella antes de ejecutar.', 1;

CREATE TABLE #Muestra (
    id_venta bigint NOT NULL,
    id_sucursal int NOT NULL,
    cantidad int NOT NULL,
    venta_neta decimal(16,2) NOT NULL
);
CREATE TABLE #Totales (
    id_sucursal int NOT NULL,
    filas bigint NOT NULL,
    tickets bigint NOT NULL,
    unidades bigint NOT NULL,
    ventas_netas decimal(38,2) NOT NULL
);
CREATE TABLE #Mediciones (
    volumen_pct int NOT NULL,
    repeticion int NOT NULL,
    filas bigint NOT NULL,
    tickets bigint NOT NULL,
    unidades bigint NOT NULL,
    ventas_netas decimal(38,2) NOT NULL,
    milisegundos decimal(19,3) NOT NULL
);

DECLARE @repeticion int = 0, @posicion int, @nivel int, @pct int,
        @inicio datetime2(7), @ms decimal(19,3);
WHILE @repeticion <= 5
BEGIN
    SET @posicion = 1;
    WHILE @posicion <= 3
    BEGIN
        SET @nivel = CASE WHEN @repeticion % 2 = 0 THEN @posicion ELSE 4 - @posicion END;
        SET @pct = CASE @nivel WHEN 1 THEN 25 WHEN 2 THEN 50 ELSE 100 END;

        TRUNCATE TABLE #Muestra;
        INSERT INTO #Muestra (id_venta, id_sucursal, cantidad, venta_neta)
        SELECT id_venta, id_sucursal, cantidad, venta_neta
        FROM #Datos
        WHERE id_venta % 4 < CASE @nivel WHEN 1 THEN 1 WHEN 2 THEN 2 ELSE 4 END;
        TRUNCATE TABLE #Totales;

        -- Mide la agregación y su materialización. La preparación queda fuera.
        SET @inicio = SYSDATETIME();
        INSERT INTO #Totales (id_sucursal, filas, tickets, unidades, ventas_netas)
        SELECT id_sucursal, COUNT_BIG(*), COUNT_BIG(DISTINCT id_venta),
               SUM(CONVERT(bigint, cantidad)), SUM(venta_neta)
        FROM #Muestra
        GROUP BY id_sucursal
        OPTION (RECOMPILE);
        SET @ms = CONVERT(decimal(19,3), DATEDIFF_BIG(microsecond, @inicio, SYSDATETIME()) / 1000.0);

        IF @repeticion > 0
            INSERT INTO #Mediciones
            SELECT @pct, @repeticion, SUM(filas), SUM(tickets), SUM(unidades), SUM(ventas_netas), @ms
            FROM #Totales;
        SET @posicion += 1;
    END;
    SET @repeticion += 1;
END;

SELECT volumen_pct, repeticion, filas, tickets, unidades, ventas_netas, milisegundos
FROM #Mediciones ORDER BY volumen_pct, repeticion;

WITH estadisticas AS (
    SELECT volumen_pct, filas, tickets, unidades, ventas_netas,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY milisegundos)
               OVER (PARTITION BY volumen_pct) AS mediana_ms,
           MIN(milisegundos) OVER (PARTITION BY volumen_pct) AS minimo_ms,
           MAX(milisegundos) OVER (PARTITION BY volumen_pct) AS maximo_ms
    FROM #Mediciones
), resumen AS (
    SELECT DISTINCT volumen_pct, filas, tickets, unidades, ventas_netas,
           mediana_ms, minimo_ms, maximo_ms
    FROM estadisticas
)
SELECT volumen_pct, filas, tickets, unidades, ventas_netas,
       CAST(mediana_ms AS decimal(19,3)) AS mediana_ms, minimo_ms, maximo_ms,
       CAST(1000.0 * filas / NULLIF(mediana_ms, 0) AS decimal(19,0)) AS filas_por_segundo,
       CAST(mediana_ms / NULLIF(MAX(CASE WHEN volumen_pct = 25 THEN mediana_ms END) OVER (), 0)
            AS decimal(12,3)) AS tiempo_relativo_al_25_pct
FROM resumen ORDER BY volumen_pct;
