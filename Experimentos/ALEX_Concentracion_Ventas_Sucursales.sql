-- Experimentación BI de PlazaVea. Abre el archivo completo en SSMS y presiona F5.
-- Las tres cuadrículas provienen de consultas de solo lectura.
USE [plazaveasimulacionbi];
GO
SET NOCOUNT ON;

-- A. Resumen. Compara el Top 5 con el total de todas las sucursales con ventas.
WITH Ventas AS (
    SELECT id_sucursal,SUM(venta_neta) AS Importe
    FROM dw.FactVentas
    GROUP BY id_sucursal
),
Ranking AS (
    SELECT Importe,ROW_NUMBER() OVER (ORDER BY Importe DESC,id_sucursal) AS Posicion
    FROM Ventas
)
SELECT COUNT_BIG(*) AS SucursalesConVentas,
       SUM(Importe) AS VentasTotales_PEN,
       SUM(CASE WHEN Posicion=1 THEN Importe ELSE 0 END) AS PrimeraSucursal_PEN,
       SUM(CASE WHEN Posicion<=5 THEN Importe ELSE 0 END) AS Top5_PEN,
       CAST(100.0*SUM(CASE WHEN Posicion<=5 THEN Importe ELSE 0 END)
            /NULLIF(SUM(Importe),0) AS decimal(9,2)) AS Top5_Pct,
       CAST(100.0*5/NULLIF(COUNT_BIG(*),0) AS decimal(9,2)) AS ReferenciaRepartoUniforme_Pct
FROM Ranking
HAVING COUNT_BIG(*)>=5;

-- B. Ranking completo, con participación individual y acumulada.
WITH Ventas AS (
    SELECT id_sucursal,SUM(venta_neta) AS Importe
    FROM dw.FactVentas
    GROUP BY id_sucursal
)
SELECT ROW_NUMBER() OVER (ORDER BY v.Importe DESC,v.id_sucursal) AS Posicion,
       s.sucursal AS Sucursal,v.Importe AS VentasNetas_PEN,
       CAST(100.0*v.Importe/NULLIF(SUM(v.Importe) OVER (),0) AS decimal(9,2)) AS Ventas_Pct,
       CAST(100.0*SUM(v.Importe) OVER (ORDER BY v.Importe DESC,v.id_sucursal ROWS UNBOUNDED PRECEDING)
            /NULLIF(SUM(v.Importe) OVER (),0) AS decimal(9,2)) AS Acumulado_Pct
FROM Ventas v JOIN dw.DimSucursal s ON s.id_sucursal=v.id_sucursal
ORDER BY Posicion;

-- C. Separar el Top 5 del resto para comprobar ambos subtotales.
WITH VentaSucursal AS (
    SELECT id_sucursal,SUM(venta_neta) AS Importe
    FROM dw.FactVentas GROUP BY id_sucursal
),
Posiciones AS (
    SELECT Importe,ROW_NUMBER() OVER (ORDER BY Importe DESC,id_sucursal) AS Posicion
    FROM VentaSucursal
),
Grupos AS (
    SELECT CASE WHEN Posicion<=5 THEN 1 ELSE 2 END AS Grupo,
           COUNT_BIG(*) AS Sucursales,SUM(Importe) AS VentasNetas_PEN
    FROM Posiciones GROUP BY CASE WHEN Posicion<=5 THEN 1 ELSE 2 END
)
SELECT CASE WHEN Grupo=1 THEN N'Top 5' ELSE N'Resto de sucursales' END AS Tramo,
       Sucursales,VentasNetas_PEN,
       CAST(100.0*VentasNetas_PEN/NULLIF(SUM(VentasNetas_PEN) OVER (),0)
            AS decimal(9,2)) AS Participacion_Pct
FROM Grupos ORDER BY Grupo;
