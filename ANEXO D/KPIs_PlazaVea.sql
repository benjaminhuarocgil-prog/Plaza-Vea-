/*
    KPIs de PlazaVea Simulado
    Abre el archivo completo en SSMS y presiona F5.
    Consulta las tablas del modelo estrella en plazaveasimulacionbi.
    Los importes están en soles. Las tasas se muestran en puntos porcentuales (12.50 equivale a 12.50 %).
    Una tasa queda NULL si su denominador es cero o no hay datos.
    Las metas se comparan con el período anterior consecutivo.
    Los porcentajes de variación requieren un valor anterior positivo.
    Los resultados semanales muestran las últimas cuatro semanas completas.
*/
USE [plazaveasimulacionbi];
GO
SET NOCOUNT ON;

-- 1. Resumen general. Una venta puede contener varias líneas.
WITH Ventas AS (
    SELECT COUNT_BIG(*) AS LineasDeVenta,
           COUNT_BIG(DISTINCT id_venta) AS Tickets,
           SUM(CONVERT(bigint, cantidad)) AS UnidadesVendidas,
           SUM(venta_neta) AS VentasNetas,
           SUM(margen_bruto) AS MargenBruto
    FROM dw.FactVentas
),
Trafico AS (
    SELECT SUM(CONVERT(bigint, visitantes)) AS Visitantes,
           SUM(CONVERT(bigint, compras)) AS ComprasTrafico
    FROM dw.FactTraficoDiario
)
SELECT v.LineasDeVenta, v.Tickets,
       COALESCE(v.UnidadesVendidas, 0) AS UnidadesVendidas,
       COALESCE(v.VentasNetas, 0) AS VentasNetas_PEN,
       COALESCE(v.MargenBruto, 0) AS MargenBruto_PEN,
       CAST(v.VentasNetas / NULLIF(v.Tickets, 0) AS decimal(19,2)) AS TicketPromedio_PEN,
       CAST(100.0 * v.MargenBruto / NULLIF(v.VentasNetas, 0) AS decimal(19,2)) AS MargenBruto_Pct,
       t.Visitantes, t.ComprasTrafico,
       CAST(100.0 * t.ComprasTrafico / NULLIF(t.Visitantes, 0) AS decimal(19,2)) AS Conversion_Pct
FROM Ventas v
CROSS JOIN Trafico t;

-- 2. Diagnóstico mensual por sucursal. Se agrega cada hecho antes de cruzarlo.
WITH VentasMes AS (
    SELECT d.anio_mes AS Periodo, f.id_sucursal,
           COUNT_BIG(DISTINCT f.id_venta) AS Tickets,
           COUNT_BIG(*) AS LineasDeVenta,
           COUNT_BIG(CASE WHEN f.descuento_pct > 0 THEN 1 END) AS LineasConDescuento,
           SUM(CONVERT(bigint, f.cantidad)) AS UnidadesVendidas,
           SUM(f.venta_neta) AS VentasNetas,
           SUM(f.margen_bruto) AS MargenBruto
    FROM dw.FactVentas f
    JOIN dw.DimFecha d ON d.id_fecha = f.id_fecha
    GROUP BY d.anio_mes, f.id_sucursal
),
TraficoMes AS (
    SELECT d.anio_mes AS Periodo, t.id_sucursal,
           SUM(CONVERT(bigint, t.visitantes)) AS Visitantes,
           SUM(CONVERT(bigint, t.compras)) AS ComprasTrafico
    FROM dw.FactTraficoDiario t
    JOIN dw.DimFecha d ON d.id_fecha = t.id_fecha
    GROUP BY d.anio_mes, t.id_sucursal
)
SELECT COALESCE(v.Periodo, t.Periodo) AS Periodo, s.sucursal AS Sucursal,
       COALESCE(v.Tickets, 0) AS Tickets,
       COALESCE(v.UnidadesVendidas, 0) AS UnidadesVendidas,
       COALESCE(v.VentasNetas, 0) AS VentasNetas_PEN,
       COALESCE(v.MargenBruto, 0) AS MargenBruto_PEN,
       CAST(v.VentasNetas / NULLIF(v.Tickets, 0) AS decimal(19,2)) AS TicketPromedio_PEN,
       CAST(100.0 * v.MargenBruto / NULLIF(v.VentasNetas, 0) AS decimal(19,2)) AS MargenBruto_Pct,
       t.Visitantes, t.ComprasTrafico,
       CAST(100.0 * t.ComprasTrafico / NULLIF(t.Visitantes, 0) AS decimal(19,2)) AS Conversion_Pct,
       CAST(100.0 * v.LineasConDescuento / NULLIF(v.LineasDeVenta, 0) AS decimal(19,2))
           AS LineasConDescuento_Pct
FROM VentasMes v
FULL OUTER JOIN TraficoMes t ON t.Periodo = v.Periodo AND t.id_sucursal = v.id_sucursal
JOIN dw.DimSucursal s ON s.id_sucursal = COALESCE(v.id_sucursal, t.id_sucursal)
ORDER BY Periodo, Sucursal;

-- 3. Participación de cada categoría en las unidades vendidas.
WITH VentasCategoria AS (
    SELECT p.categoria AS Categoria,
           SUM(CONVERT(bigint, f.cantidad)) AS UnidadesVendidas,
           SUM(f.venta_neta) AS VentasNetas,
           SUM(f.margen_bruto) AS MargenBruto
    FROM dw.FactVentas f
    JOIN dw.DimProducto p ON p.id_producto = f.id_producto
    GROUP BY p.categoria
)
SELECT Categoria, UnidadesVendidas, VentasNetas AS VentasNetas_PEN,
       MargenBruto AS MargenBruto_PEN,
       CAST(100.0 * UnidadesVendidas / NULLIF(SUM(UnidadesVendidas) OVER (), 0)
           AS decimal(19,2)) AS ParticipacionUnidades_Pct
FROM VentasCategoria
ORDER BY UnidadesVendidas DESC, Categoria;

-- 4. Cumplimiento de abastecimiento mensual por sucursal.
SELECT CONVERT(char(7), a.mes, 126) AS Periodo, a.sucursal AS Sucursal,
       SUM(CONVERT(bigint, a.pedidos_generados)) AS PedidosGenerados,
       SUM(CONVERT(bigint, a.pedidos_atrasados)) AS PedidosAtrasados,
       CAST(100.0 * SUM(CONVERT(bigint, a.pedidos_atrasados))
           / NULLIF(SUM(CONVERT(bigint, a.pedidos_generados)), 0)
           AS decimal(19,2)) AS PedidosAtrasados_Pct,
       SUM(CONVERT(bigint, a.unidades_no_entregadas)) AS UnidadesNoEntregadas
FROM bi.vw_Abastecimiento a
GROUP BY a.mes, a.id_sucursal, a.sucursal
ORDER BY Periodo, Sucursal;

-- 5. Tickets por día. Meta: aumentar 5 % frente al día anterior.
WITH TicketsDia AS (
    SELECT id_fecha, COUNT_BIG(DISTINCT id_venta) AS Tickets
    FROM dw.FactVentas
    GROUP BY id_fecha
),
RangoVentas AS (
    SELECT MIN(id_fecha) AS PrimeraFecha, MAX(id_fecha) AS UltimaFecha
    FROM TicketsDia
),
Dias AS (
    SELECT d.fecha AS Fecha, COALESCE(t.Tickets, 0) AS Tickets
    FROM dw.DimFecha d
    CROSS JOIN RangoVentas r
    LEFT JOIN TicketsDia t ON t.id_fecha = d.id_fecha
    WHERE d.id_fecha BETWEEN r.PrimeraFecha AND r.UltimaFecha
)
SELECT a.Fecha, a.Tickets, p.Tickets AS TicketsDiaAnterior,
       CAST(100.0 * (a.Tickets - p.Tickets) / NULLIF(p.Tickets, 0)
           AS decimal(19,2)) AS Variacion_Pct,
       5.00 AS MetaIncremento_Pct,
       CASE WHEN p.Tickets IS NULL OR p.Tickets = 0 THEN N'Sin base comparable'
            WHEN a.Tickets >= 1.05 * p.Tickets THEN N'Cumple'
            ELSE N'No cumple' END AS EstadoMeta
FROM Dias a
LEFT JOIN Dias p ON p.Fecha = DATEADD(day, -1, a.Fecha)
ORDER BY a.Fecha DESC;

-- 6. Unidades semanales por producto y sucursal. La semana inicia el lunes.
-- Cambia @SemanasAMostrar si deseas ver más semanas completas.
DECLARE @SemanasAMostrar int = 4;
DECLARE @PrimeraFecha date, @UltimaFecha date;

SELECT @PrimeraFecha = MIN(d.fecha), @UltimaFecha = MAX(d.fecha)
FROM dw.FactVentas f
JOIN dw.DimFecha d ON d.id_fecha = f.id_fecha;

DECLARE @PrimerLunesCompleto date = DATEADD(day,
    (7 - DATEDIFF(day, CONVERT(date,'19000101'), @PrimeraFecha) % 7) % 7, @PrimeraFecha);
DECLARE @FinSemanas date = DATEADD(day,
    -(DATEDIFF(day, CONVERT(date,'19000101'), DATEADD(day,1,@UltimaFecha)) % 7),
    DATEADD(day,1,@UltimaFecha));
DECLARE @InicioSemanas date = DATEADD(week, -@SemanasAMostrar, @FinSemanas);

WITH VentasSemana AS (
    SELECT DATEADD(day, -(DATEDIFF(day, CONVERT(date,'19000101'), d.fecha) % 7),
                   d.fecha) AS SemanaInicio,
           f.id_sucursal, f.id_producto,
           SUM(CONVERT(bigint, f.cantidad)) AS Unidades
    FROM dw.FactVentas f
    JOIN dw.DimFecha d ON d.id_fecha = f.id_fecha
    WHERE d.fecha >= @PrimerLunesCompleto
      AND d.fecha >= DATEADD(week,-1,@InicioSemanas)
      AND d.fecha < @FinSemanas
    GROUP BY DATEADD(day, -(DATEDIFF(day, CONVERT(date,'19000101'), d.fecha) % 7),
                     d.fecha), f.id_sucursal, f.id_producto
),
Semanas AS (
    SELECT fecha AS SemanaInicio
    FROM dw.DimFecha
    WHERE fecha >= @InicioSemanas
      AND fecha >= @PrimerLunesCompleto
      AND fecha < @FinSemanas
      AND DATEDIFF(day, CONVERT(date,'19000101'), fecha) % 7 = 0
),
Combinaciones AS (
    SELECT w.SemanaInicio, v.id_producto, v.id_sucursal
    FROM Semanas w
    JOIN VentasSemana v ON v.SemanaInicio IN (w.SemanaInicio, DATEADD(week,-1,w.SemanaInicio))
    GROUP BY w.SemanaInicio, v.id_producto, v.id_sucursal
)
SELECT c.SemanaInicio, DATEADD(day,6,c.SemanaInicio) AS SemanaFin,
       s.sucursal AS Sucursal, p.id_producto, p.producto AS Producto,
       COALESCE(a.Unidades,0) AS UnidadesVendidas,
       CASE WHEN DATEADD(week,-1,c.SemanaInicio) >= @PrimerLunesCompleto
            THEN COALESCE(b.Unidades,0) END AS UnidadesSemanaAnterior,
       CAST(100.0 * (COALESCE(a.Unidades,0) - b.Unidades) / NULLIF(b.Unidades,0)
           AS decimal(19,2)) AS Variacion_Pct,
       5.00 AS MetaIncremento_Pct,
       CASE WHEN b.Unidades IS NULL OR b.Unidades = 0 THEN N'Sin base comparable'
            WHEN COALESCE(a.Unidades,0) >= 1.05 * b.Unidades THEN N'Cumple'
            ELSE N'No cumple' END AS EstadoMeta
FROM Combinaciones c
JOIN dw.DimSucursal s ON s.id_sucursal = c.id_sucursal
JOIN dw.DimProducto p ON p.id_producto = c.id_producto
LEFT JOIN VentasSemana a ON a.SemanaInicio = c.SemanaInicio
    AND a.id_sucursal = c.id_sucursal AND a.id_producto = c.id_producto
LEFT JOIN VentasSemana b ON b.SemanaInicio = DATEADD(week,-1,c.SemanaInicio)
    AND b.id_sucursal = c.id_sucursal AND b.id_producto = c.id_producto
ORDER BY c.SemanaInicio DESC, Sucursal, Producto, p.id_producto;

-- 7. Frecuencia de compra mensual de PlazaVea.
-- Clientes compradores: clientes únicos con al menos un ticket en el mes.
WITH ComprasMes AS (
    SELECT d.anio_mes AS Periodo,
           COUNT_BIG(DISTINCT f.id_venta) AS Tickets,
           COUNT_BIG(DISTINCT f.id_cliente) AS ClientesCompradores
    FROM dw.FactVentas f
    JOIN dw.DimFecha d ON d.id_fecha = f.id_fecha
    GROUP BY d.anio_mes
)
SELECT Periodo, Tickets, ClientesCompradores,
       CAST(CAST(Tickets AS decimal(25,6)) / NULLIF(ClientesCompradores,0)
           AS decimal(19,4)) AS TicketsPorCliente
FROM ComprasMes
ORDER BY Periodo DESC;

-- 8. Seguimiento de metas mensuales a nivel general.
-- Las primeras y últimas fechas del corte deben cubrir todo un mes para
-- que se compare. Si no hay un mes anterior consecutivo, no se evalúa.
WITH VentasMes AS (
    SELECT DATEFROMPARTS(d.anio,d.mes,1) AS Mes,
           MIN(d.fecha) AS PrimeraFecha, MAX(d.fecha) AS UltimaFecha,
           COUNT_BIG(DISTINCT f.id_venta) AS Tickets,
           COUNT_BIG(DISTINCT f.id_cliente) AS Clientes,
           SUM(f.venta_neta) AS VentasNetas,
           SUM(f.margen_bruto) AS MargenBruto
    FROM dw.FactVentas f
    JOIN dw.DimFecha d ON d.id_fecha = f.id_fecha
    GROUP BY DATEFROMPARTS(d.anio,d.mes,1)
),
TraficoMes AS (
    SELECT DATEFROMPARTS(d.anio,d.mes,1) AS Mes,
           MIN(d.fecha) AS PrimeraFecha, MAX(d.fecha) AS UltimaFecha,
           SUM(CONVERT(bigint,t.compras)) AS Compras,
           SUM(CONVERT(bigint,t.visitantes)) AS Visitantes
    FROM dw.FactTraficoDiario t
    JOIN dw.DimFecha d ON d.id_fecha = t.id_fecha
    GROUP BY DATEFROMPARTS(d.anio,d.mes,1)
),
Mediciones AS (
    SELECT v.Mes, k.KPI, k.Valor, k.Meta, k.Escala,
           CASE WHEN v.PrimeraFecha = v.Mes AND v.UltimaFecha = EOMONTH(v.Mes)
                THEN 1 ELSE 0 END AS MesCompleto
    FROM VentasMes v
    CROSS APPLY (VALUES
       (N'Ventas totales', CAST(v.VentasNetas AS decimal(28,8)), 5, N'%'),
       (N'Ticket promedio', CAST(v.VentasNetas / NULLIF(v.Tickets,0) AS decimal(28,8)), 5, N'%'),
       (N'Margen bruto', CAST(v.MargenBruto AS decimal(28,8)), 5, N'%'),
       (N'Frecuencia de compra',
        CAST(CAST(v.Tickets AS decimal(25,8)) / NULLIF(v.Clientes,0) AS decimal(28,8)), 5, N'%')
    ) k(KPI, Valor, Meta, Escala)
    UNION ALL
    SELECT t.Mes, N'Tasa de conversión',
           CAST(100.0 * t.Compras / NULLIF(t.Visitantes,0) AS decimal(28,8)), 3, N'pp',
           CASE WHEN t.PrimeraFecha = t.Mes AND t.UltimaFecha = EOMONTH(t.Mes)
                THEN 1 ELSE 0 END
    FROM TraficoMes t
)
SELECT CONVERT(char(7), a.Mes, 126) AS Periodo, a.KPI,
       CAST(a.Valor AS decimal(24,4)) AS ValorActual,
       CAST(p.Valor AS decimal(24,4)) AS ValorMesAnterior,
       CAST(c.Variacion AS decimal(24,4)) AS Variacion,
       a.Meta AS MetaIncremento, a.Escala AS UnidadDeVariacion,
       CASE WHEN c.Variacion IS NULL THEN N'Sin base comparable'
            WHEN c.Variacion >= a.Meta THEN N'Cumple'
            ELSE N'No cumple' END AS EstadoMeta
FROM Mediciones a
LEFT JOIN Mediciones p ON p.KPI = a.KPI AND p.Mes = DATEADD(month,-1,a.Mes)
CROSS APPLY (VALUES (
    CASE WHEN a.MesCompleto = 1 AND p.MesCompleto = 1 THEN
        CASE WHEN a.Escala = N'pp' THEN a.Valor - p.Valor
             WHEN p.Valor > 0 THEN 100.0 * (a.Valor - p.Valor) / NULLIF(p.Valor,0)
        END
    END
)) c(Variacion)
ORDER BY a.Mes DESC, a.KPI;
