-- Experimentación BI de PlazaVea. Abre el archivo completo en SSMS y presiona F5.
-- Las tres cuadrículas provienen de consultas de solo lectura.
USE [plazaveasimulacionbi];
GO
SET NOCOUNT ON;

-- A. Comparación diaria por tipo de día. Una fecha cuenta una sola vez para la red.
WITH Limites AS (
    SELECT MIN(id_fecha) AS Inicio,MAX(id_fecha) AS Fin FROM dw.FactVentas
),
VentaDia AS (
    SELECT id_fecha,SUM(venta_neta) AS Importe,
           COUNT_BIG(DISTINCT id_venta) AS Tickets
    FROM dw.FactVentas GROUP BY id_fecha
)
SELECT CASE WHEN d.es_fin_de_semana=1 THEN N'Fin de semana' ELSE N'Lunes a viernes' END AS TipoDia,
       MIN(d.fecha) AS FechaDesde, MAX(d.fecha) AS FechaHasta,
       COUNT_BIG(*) AS Dias,
       SUM(COALESCE(v.Importe,0)) AS VentasNetas_PEN,
       COALESCE(SUM(v.Tickets),0) AS Tickets,
       CAST(SUM(COALESCE(v.Importe,0))/COUNT_BIG(*) AS decimal(19,2)) AS VentaPromedioDiaria_PEN,
       CAST(CAST(COALESCE(SUM(v.Tickets),0) AS decimal(25,6))/COUNT_BIG(*) AS decimal(19,2))
           AS TicketsPromedioDiario
FROM dw.DimFecha d CROSS JOIN Limites l
LEFT JOIN VentaDia v ON v.id_fecha=d.id_fecha
WHERE d.id_fecha BETWEEN l.Inicio AND l.Fin
GROUP BY d.es_fin_de_semana ORDER BY d.es_fin_de_semana;

-- B. Desglose de lunes a domingo con el mismo alcance de fechas.
WITH Limites AS (
    SELECT MIN(id_fecha) AS Inicio,MAX(id_fecha) AS Fin FROM dw.FactVentas
),
VentaDia AS (
    SELECT id_fecha,SUM(venta_neta) AS Importe
    FROM dw.FactVentas GROUP BY id_fecha
)
SELECT CHOOSE(d.dia_semana,N'Lunes',N'Martes',N'Miércoles',N'Jueves',N'Viernes',N'Sábado',N'Domingo') AS Dia,
       COUNT_BIG(*) AS Fechas,
       SUM(COALESCE(v.Importe,0)) AS VentasNetas_PEN,
       CAST(SUM(COALESCE(v.Importe,0))/COUNT_BIG(*) AS decimal(19,2)) AS VentaPromedioDiaria_PEN
FROM dw.DimFecha d CROSS JOIN Limites l
LEFT JOIN VentaDia v ON v.id_fecha=d.id_fecha
WHERE d.id_fecha BETWEEN l.Inicio AND l.Fin
GROUP BY d.dia_semana ORDER BY d.dia_semana;

-- C. Control por semanas completas. Excluye semanas con calendario incompleto.
-- 1 de enero de 1900 fue lunes. El cálculo no depende de SET DATEFIRST.
WITH Limites AS (
    SELECT MIN(id_fecha) AS Inicio,MAX(id_fecha) AS Fin FROM dw.FactVentas
),
VentaDia AS (
    SELECT id_fecha,SUM(venta_neta) AS Importe
    FROM dw.FactVentas GROUP BY id_fecha
),
Dias AS (
    SELECT DATEADD(day,-(DATEDIFF(day,CONVERT(date,'19000101'),d.fecha)%7),d.fecha) AS Lunes,
           d.es_fin_de_semana,COALESCE(v.Importe,0) AS Importe
    FROM dw.DimFecha d CROSS JOIN Limites l
    LEFT JOIN VentaDia v ON v.id_fecha=d.id_fecha
    WHERE d.id_fecha BETWEEN l.Inicio AND l.Fin
),
Semanas AS (
    SELECT Lunes,
           AVG(CASE WHEN es_fin_de_semana=0 THEN Importe END) AS PromedioEntreSemana,
           AVG(CASE WHEN es_fin_de_semana=1 THEN Importe END) AS PromedioFinDeSemana
    FROM Dias
    GROUP BY Lunes
    HAVING COUNT_BIG(*)=7 AND COUNT_BIG(CASE WHEN es_fin_de_semana=1 THEN 1 END)=2
)
SELECT MIN(Lunes) AS PrimeraSemanaInicio,
       DATEADD(day,6,MAX(Lunes)) AS UltimaSemanaFin,
       COUNT_BIG(*) AS SemanasCompletas,
       COUNT_BIG(CASE WHEN PromedioFinDeSemana>PromedioEntreSemana THEN 1 END) AS GanaFinDeSemana,
       COUNT_BIG(CASE WHEN PromedioFinDeSemana<PromedioEntreSemana THEN 1 END) AS GanaEntreSemana,
       COUNT_BIG(CASE WHEN PromedioFinDeSemana=PromedioEntreSemana THEN 1 END) AS Empates
FROM Semanas;
