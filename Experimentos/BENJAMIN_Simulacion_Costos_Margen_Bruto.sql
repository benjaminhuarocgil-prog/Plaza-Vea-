-- Experimentación BI de PlazaVea. Abre el archivo completo en SSMS y presiona F5.
-- Las tres cuadrículas provienen de consultas de solo lectura.
USE [plazaveasimulacionbi];
GO
SET NOCOUNT ON;

-- A. La misma venta neta observada con tres escenarios de costo.
WITH Base AS (
    SELECT CAST(SUM(venta_neta) AS decimal(28,2)) AS Venta,
           CAST(SUM(costo_total) AS decimal(28,2)) AS Costo
    FROM dw.FactVentas
)
SELECT e.Aumento_Pct AS AumentoCosto_Pct,b.Venta AS VentasNetas_PEN,
       CAST(b.Costo*e.Factor AS decimal(28,2)) AS CostoEscenario_PEN,
       CAST(b.Venta-b.Costo*e.Factor AS decimal(28,2)) AS MargenBruto_PEN,
       CAST(100.0*(b.Venta-b.Costo*e.Factor)/NULLIF(b.Venta,0) AS decimal(9,2))
           AS MargenBruto_Pct,
       CAST(100.0*b.Costo*(e.Factor-1)/NULLIF(b.Venta,0) AS decimal(9,2)) AS CaidaMargen_pp
FROM Base b
CROSS JOIN (VALUES (0,1.00),(5,1.05),(10,1.10)) e(Aumento_Pct,Factor)
ORDER BY AumentoCosto_Pct;

-- B. Exposición de cada sucursal bajo el escenario de aumento del 10 %.
WITH BaseSucursal AS (
    SELECT id_sucursal,CAST(SUM(venta_neta) AS decimal(28,2)) AS Venta,
           CAST(SUM(costo_total) AS decimal(28,2)) AS Costo
    FROM dw.FactVentas GROUP BY id_sucursal
)
SELECT s.sucursal AS Sucursal,b.Venta AS VentasNetas_PEN,
       CAST(100.0*(b.Venta-b.Costo)/NULLIF(b.Venta,0) AS decimal(9,2)) AS MargenBase_Pct,
       CAST(100.0*(b.Venta-1.10*b.Costo)/NULLIF(b.Venta,0) AS decimal(9,2)) AS MargenConAumento_Pct,
       CAST(100.0*0.10*b.Costo/NULLIF(b.Venta,0) AS decimal(9,2)) AS CaidaMargen_pp
FROM BaseSucursal b JOIN dw.DimSucursal s ON s.id_sucursal=b.id_sucursal
ORDER BY CaidaMargen_pp DESC,Sucursal;

-- C. Umbral ilustrativo del 30 % para las sucursales con venta neta positiva.
DECLARE @UmbralMargen_Pct decimal(5,2)=30.00;
WITH BaseSucursal AS (
    SELECT id_sucursal,CAST(SUM(venta_neta) AS decimal(28,2)) AS Venta,
           CAST(SUM(costo_total) AS decimal(28,2)) AS Costo
    FROM dw.FactVentas
    GROUP BY id_sucursal
    HAVING SUM(venta_neta)>0
)
SELECT e.Aumento_Pct AS AumentoCosto_Pct,@UmbralMargen_Pct AS UmbralMargen_Pct,
       COUNT_BIG(b.id_sucursal) AS SucursalesEvaluadas,
       COUNT_BIG(CASE WHEN 100.0*(b.Venta-b.Costo*e.Factor)
                           < @UmbralMargen_Pct*b.Venta THEN 1 END) AS SucursalesBajoUmbral
FROM (VALUES (0,1.00),(5,1.05),(10,1.10)) e(Aumento_Pct,Factor)
LEFT JOIN BaseSucursal b ON 1=1
GROUP BY e.Aumento_Pct
ORDER BY e.Aumento_Pct;
