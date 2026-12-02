-- Experimentación BI de PlazaVea. Abre el archivo completo en SSMS y presiona F5.
-- Las tres cuadrículas provienen de consultas de solo lectura.
USE [plazaveasimulacionbi];
GO
SET NOCOUNT ON;

-- A. Cuadrícula general con los dos métodos de pago.
WITH Pagos AS (
    SELECT f.id_metodo_pago,
           COUNT_BIG(DISTINCT f.id_venta) AS Tickets,
           SUM(f.venta_neta) AS VentasNetas_PEN
    FROM dw.FactVentas f
    GROUP BY f.id_metodo_pago
)
SELECT m.metodo AS Metodo, p.Tickets, p.VentasNetas_PEN,
       CAST(100.0*p.Tickets/NULLIF(SUM(p.Tickets) OVER (),0) AS decimal(9,2)) AS Tickets_Pct,
       CAST(100.0*p.VentasNetas_PEN/NULLIF(SUM(p.VentasNetas_PEN) OVER (),0)
            AS decimal(9,2)) AS Ventas_Pct
FROM Pagos p JOIN dw.DimMetodoPago m ON m.id_metodo_pago=p.id_metodo_pago
ORDER BY p.VentasNetas_PEN DESC;

-- B. Cuadrícula por sucursal. Se conserva el mismo alcance para los dos métodos.
WITH PagosSucursal AS (
    SELECT f.id_sucursal,f.id_metodo_pago,
           COUNT_BIG(DISTINCT f.id_venta) AS Tickets,
           SUM(f.venta_neta) AS Importe
    FROM dw.FactVentas f
    GROUP BY f.id_sucursal,f.id_metodo_pago
)
SELECT s.sucursal AS Sucursal,m.metodo AS Metodo,p.Tickets,p.Importe AS VentasNetas_PEN,
       CAST(100.0*p.Importe/NULLIF(SUM(p.Importe) OVER (PARTITION BY p.id_sucursal),0)
            AS decimal(9,2)) AS ParticipacionEnSucursal_Pct
FROM PagosSucursal p
JOIN dw.DimSucursal s ON s.id_sucursal=p.id_sucursal
JOIN dw.DimMetodoPago m ON m.id_metodo_pago=p.id_metodo_pago
ORDER BY Sucursal,p.Importe DESC;

-- C. Verificar que los dos métodos cubren todo el conjunto.
WITH Datos AS (
    SELECT COUNT_BIG(DISTINCT f.id_venta) AS TicketsBase,
           COUNT_BIG(DISTINCT CASE WHEN m.metodo IN (N'Efectivo',N'Tarjeta')
                                  THEN f.id_venta END) AS TicketsEfectivoTarjeta,
           SUM(f.venta_neta) AS VentasBase_PEN,
           SUM(CASE WHEN m.metodo IN (N'Efectivo',N'Tarjeta')
                    THEN f.venta_neta ELSE 0 END) AS VentasEfectivoTarjeta_PEN,
           COUNT_BIG(DISTINCT m.metodo) AS MetodosObservados
    FROM dw.FactVentas f
    JOIN dw.DimMetodoPago m ON m.id_metodo_pago=f.id_metodo_pago
)
SELECT TicketsBase,TicketsEfectivoTarjeta,VentasBase_PEN,VentasEfectivoTarjeta_PEN,MetodosObservados,
       CASE WHEN TicketsBase=0 THEN N'Sin ventas'
            WHEN TicketsBase=TicketsEfectivoTarjeta AND VentasBase_PEN=VentasEfectivoTarjeta_PEN
                 AND MetodosObservados=2 THEN N'Coinciden el total y los dos métodos'
            ELSE N'Revisar los métodos observados' END AS Control
FROM Datos;
