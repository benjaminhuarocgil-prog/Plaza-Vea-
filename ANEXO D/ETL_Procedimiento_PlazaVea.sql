-- Carga inicial con INSERT, como el script de carga directa de la cafetería.
USE [PlazaVea_DM];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;
SET DATEFIRST 1;
IF DB_NAME() <> N'PlazaVea_DM'
    THROW 51310, N'Ejecuta primero PlazaVea_Datamart_SQLServer.sql y abre PlazaVea_DM.', 1;
IF OBJECT_ID(N'plazaveasimulacionbi.dbo.DetalleVenta', N'U') IS NULL
    THROW 51311, N'Ejecuta primero PlazaVeaSimuladoBI_Completo.sql para crear el origen.', 1;
IF OBJECT_ID(N'dbo.FactVentas', N'U') IS NULL
    THROW 51312, N'Ejecuta primero PlazaVea_Datamart_SQLServer.sql para crear el destino.', 1;
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

DECLARE @estado nvarchar(160);
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @bloqueo int;
    EXEC @bloqueo = sys.sp_getapplock @Resource=N'PlazaVea_DM_ETL',
        @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=60000;
    IF @bloqueo < 0
        THROW 51302, N'Hay otra carga en curso. Vuelve a intentarlo.', 1;

    IF EXISTS (SELECT 1 FROM dbo.DimFecha)
       OR EXISTS (SELECT 1 FROM dbo.DimSucursal)
       OR EXISTS (SELECT 1 FROM dbo.DimProducto)
       OR EXISTS (SELECT 1 FROM dbo.DimCliente)
       OR EXISTS (SELECT 1 FROM dbo.DimEmpleado)
       OR EXISTS (SELECT 1 FROM dbo.DimMetodoPago)
       OR EXISTS (SELECT 1 FROM dbo.DimCanal)
       OR EXISTS (SELECT 1 FROM dbo.FactVentas)
       OR EXISTS (SELECT 1 FROM dbo.FactTraficoDiario)
       OR EXISTS (SELECT 1 FROM dbo.FactContextoMensual)
       OR EXISTS (SELECT 1 FROM dbo.FactInventarioActual)
        SET @estado = N'El datamart ya tiene datos. Usa el ETL almacenado si deseas recargarlo.';
    ELSE
    BEGIN
/* DIMENSIONES 100% calcadas de sus registros originales: jamás se
   vuelve a sortear la edad, DNI, producto, tienda o personal. */
INSERT INTO dbo.DimFecha
(id_fecha,fecha,anio,trimestre,mes,nombre_mes,anio_mes,dia,dia_semana,es_fin_de_semana,es_quincena)
SELECT YEAR(f.fecha)*10000 + MONTH(f.fecha)*100 + DAY(f.fecha),f.fecha,
       YEAR(f.fecha),DATEPART(quarter,f.fecha),MONTH(f.fecha),
       CHOOSE(MONTH(f.fecha),N'Enero',N'Febrero',N'Marzo',N'Abril',N'Mayo',N'Junio',
          N'Julio',N'Agosto',N'Septiembre',N'Octubre',N'Noviembre',N'Diciembre'),
       CONCAT(YEAR(f.fecha),'-',RIGHT(CONCAT('0',MONTH(f.fecha)),2)),
       DAY(f.fecha),DATEPART(weekday,f.fecha),
       CASE WHEN DATEPART(weekday,f.fecha) IN (6,7) THEN 1 ELSE 0 END,
       CASE WHEN DAY(f.fecha) IN (15,30) THEN 1 ELSE 0 END
FROM (
    SELECT DATEADD(day, n.dia, CONVERT(date,'20250101')) AS fecha
    FROM (
        SELECT u.n + 10*d.n + 100*c.n AS dia
        FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) u(n)
        CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) d(n)
        CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) c(n)
    ) n
    WHERE n.dia <= DATEDIFF(day,'20250101','20261031')
    UNION SELECT CONVERT(date,fecha_hora) FROM [plazaveasimulacionbi].dbo.Venta
    UNION SELECT fecha FROM [plazaveasimulacionbi].dbo.TraficoDiario
    UNION SELECT mes FROM [plazaveasimulacionbi].dbo.ContextoSucursalMes
    UNION SELECT fecha_corte FROM [plazaveasimulacionbi].dbo.InventarioActual
) f;

INSERT INTO dbo.DimSucursal
(id_sucursal,sucursal,distrito,provincia,departamento,perfil_zona,categoria_favorita_1,categoria_favorita_2)
SELECT s.id_sucursal,s.nombre,s.distrito,s.provincia,s.departamento,s.perfil_zona,
       c1.nombre,c2.nombre
FROM [plazaveasimulacionbi].dbo.Sucursal s
JOIN [plazaveasimulacionbi].dbo.Categoria c1 ON c1.id_categoria=s.categoria_preferida_1
JOIN [plazaveasimulacionbi].dbo.Categoria c2 ON c2.id_categoria=s.categoria_preferida_2;

INSERT INTO dbo.DimProducto
(id_producto,sku,producto,marca,categoria,seccion,presentacion,proveedor,precio_referencia,costo_referencia)
SELECT p.id_producto,p.sku,p.descripcion,p.marca,c.nombre,c.seccion,p.presentacion,
       pr.razon_social,p.precio_referencia,p.costo_unitario
FROM [plazaveasimulacionbi].dbo.Producto p
JOIN [plazaveasimulacionbi].dbo.Categoria c ON c.id_categoria=p.id_categoria
JOIN [plazaveasimulacionbi].dbo.Proveedor pr ON pr.id_proveedor=p.id_proveedor;

INSERT INTO dbo.DimCliente
(id_cliente,dni_ficticio,nombres,apellidos,fecha_nacimiento,origen_nombre,fecha_registro)
SELECT id_cliente,dni,nombres,apellidos,fecha_nacimiento,origen_nombre,fecha_registro
FROM [plazaveasimulacionbi].dbo.Cliente;
INSERT INTO dbo.DimEmpleado
(id_empleado,dni_ficticio,nombres,apellidos,fecha_nacimiento,cargo,fecha_ingreso)
SELECT id_empleado,dni,nombres,apellidos,fecha_nacimiento,cargo,fecha_ingreso FROM [plazaveasimulacionbi].dbo.Empleado;
INSERT INTO dbo.DimMetodoPago(id_metodo_pago,metodo)
SELECT id_metodo_pago,metodo FROM [plazaveasimulacionbi].dbo.MetodoPago;
INSERT INTO dbo.DimCanal(id_canal,canal)
SELECT id_canal,canal FROM [plazaveasimulacionbi].dbo.CanalVenta;

/* Inserción hechos después de todas las dimensiones: FK quedan ACTIVAS. */
INSERT INTO dbo.FactVentas
(id_detalle,id_venta,id_fecha,id_sucursal,id_producto,id_cliente,id_empleado,
 id_metodo_pago,id_canal,cantidad,precio_lista_unitario,precio_neto_unitario,
 descuento_pct,venta_bruta,descuento_total,venta_neta,costo_total,margen_bruto)
SELECT d.id_detalle,v.id_venta,
       YEAR(v.fecha_hora)*10000 + MONTH(v.fecha_hora)*100 + DAY(v.fecha_hora),
       v.id_sucursal,d.id_producto,v.id_cliente,v.id_empleado,v.id_metodo_pago,v.id_canal,
       d.cantidad,d.precio_lista_unitario,d.precio_neto_unitario,d.descuento_pct,
       d.subtotal_bruto,d.importe_descuento,d.total_linea,d.costo_linea,d.margen_linea
FROM [plazaveasimulacionbi].dbo.DetalleVenta d JOIN [plazaveasimulacionbi].dbo.Venta v ON v.id_venta=d.id_venta;

INSERT INTO dbo.FactTraficoDiario(id_fecha,id_sucursal,visitantes,compras)
SELECT YEAR(fecha)*10000+MONTH(fecha)*100+DAY(fecha),id_sucursal,visitantes,cantidad_ventas
FROM [plazaveasimulacionbi].dbo.TraficoDiario;

INSERT INTO dbo.FactContextoMensual
(id_fecha,id_sucursal,indice_precio,quiebre_stock_pct,demora_proveedor_dias,
 promociones_pct,indice_competencia,tasa_conversion_esperada)
SELECT YEAR(mes)*10000+MONTH(mes)*100+DAY(mes),id_sucursal,indice_precio,
       quiebre_stock_pct,demora_proveedor_dias,promociones_pct,indice_competencia,
       tasa_conversion_esperada
FROM [plazaveasimulacionbi].dbo.ContextoSucursalMes;

INSERT INTO dbo.FactInventarioActual
(id_fecha,id_sucursal,id_producto,stock_actual,stock_minimo)
SELECT YEAR(fecha_corte)*10000+MONTH(fecha_corte)*100+DAY(fecha_corte),
       id_sucursal,id_producto,stock_actual,stock_minimo
FROM [plazaveasimulacionbi].dbo.InventarioActual;



IF (SELECT COUNT_BIG(*) FROM dbo.FactVentas) <> (SELECT COUNT_BIG(*) FROM [plazaveasimulacionbi].dbo.DetalleVenta)
    THROW 51010, N'El número de líneas del datamart difiere del origen.', 1;

IF (SELECT COUNT_BIG(*) FROM dbo.FactTraficoDiario) <> (SELECT COUNT_BIG(*) FROM [plazaveasimulacionbi].dbo.TraficoDiario)
   OR (SELECT COUNT_BIG(*) FROM dbo.FactContextoMensual) <> (SELECT COUNT_BIG(*) FROM [plazaveasimulacionbi].dbo.ContextoSucursalMes)
   OR (SELECT COUNT_BIG(*) FROM dbo.FactInventarioActual) <> (SELECT COUNT_BIG(*) FROM [plazaveasimulacionbi].dbo.InventarioActual)
    THROW 51011, N'Los conteos de los hechos del datamart difieren del origen.', 1;

        SET @estado = N'Carga inicial completada';
    END;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

    -- Resultados de la carga en la pestaña Resultados de SSMS.
    SELECT @estado AS Estado, SYSDATETIME() AS FechaDeRevision;

    SELECT N'DimFecha' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.DimFecha
    UNION ALL
    SELECT N'DimSucursal' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.DimSucursal
    UNION ALL
    SELECT N'DimProducto' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.DimProducto
    UNION ALL
    SELECT N'DimCliente' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.DimCliente
    UNION ALL
    SELECT N'DimEmpleado' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.DimEmpleado
    UNION ALL
    SELECT N'DimMetodoPago' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.DimMetodoPago
    UNION ALL
    SELECT N'DimCanal' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.DimCanal
    UNION ALL
    SELECT N'FactVentas' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.FactVentas
    UNION ALL
    SELECT N'FactTraficoDiario' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.FactTraficoDiario
    UNION ALL
    SELECT N'FactContextoMensual' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.FactContextoMensual
    UNION ALL
    SELECT N'FactInventarioActual' AS Tabla, COUNT_BIG(*) AS Filas FROM dbo.FactInventarioActual;

    -- Indicadores calculados sobre todas las ventas cargadas.
    SELECT COUNT_BIG(*) AS LineasDeVenta,
           COUNT_BIG(DISTINCT id_venta) AS Tickets,
           COALESCE(SUM(CONVERT(bigint,cantidad)),0) AS Unidades,
           COALESCE(SUM(venta_neta),0) AS VentasNetas,
           COALESCE(SUM(margen_bruto),0) AS MargenBruto
    FROM dbo.FactVentas;

    -- Resumen de ventas por sucursal.
    SELECT s.sucursal AS Sucursal, COUNT_BIG(DISTINCT f.id_venta) AS Tickets,
           SUM(f.venta_neta) AS VentasNetas, SUM(f.margen_bruto) AS MargenBruto
    FROM dbo.FactVentas f
    JOIN dbo.DimSucursal s ON s.id_sucursal=f.id_sucursal
    GROUP BY s.id_sucursal, s.sucursal
    ORDER BY VentasNetas DESC, s.id_sucursal;

    SELECT TOP (10) N'DimFecha' AS Tabla, *
    FROM dbo.DimFecha ORDER BY id_fecha;

    SELECT TOP (10) N'DimSucursal' AS Tabla, *
    FROM dbo.DimSucursal ORDER BY id_sucursal;

    SELECT TOP (10) N'DimProducto' AS Tabla, *
    FROM dbo.DimProducto ORDER BY id_producto;

    SELECT TOP (10) N'DimCliente' AS Tabla, id_cliente, origen_nombre, fecha_registro
    FROM dbo.DimCliente ORDER BY id_cliente;

    SELECT TOP (10) N'DimEmpleado' AS Tabla, id_empleado, cargo, fecha_ingreso
    FROM dbo.DimEmpleado ORDER BY id_empleado;

    SELECT TOP (10) N'DimMetodoPago' AS Tabla, *
    FROM dbo.DimMetodoPago ORDER BY id_metodo_pago;

    SELECT TOP (10) N'DimCanal' AS Tabla, *
    FROM dbo.DimCanal ORDER BY id_canal;

    SELECT TOP (10) N'FactVentas' AS Tabla, *
    FROM dbo.FactVentas ORDER BY id_detalle DESC;

    SELECT TOP (10) N'FactTraficoDiario' AS Tabla, *
    FROM dbo.FactTraficoDiario ORDER BY id_fecha DESC, id_sucursal;

    SELECT TOP (10) N'FactContextoMensual' AS Tabla, *
    FROM dbo.FactContextoMensual ORDER BY id_fecha DESC, id_sucursal;

    SELECT TOP (10) N'FactInventarioActual' AS Tabla, *
    FROM dbo.FactInventarioActual ORDER BY id_sucursal, id_producto;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
GO
