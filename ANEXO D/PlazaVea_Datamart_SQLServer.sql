-- Crea el datamart de PlazaVea como una base separada.
USE [master];
GO
IF DB_ID(N'PlazaVea_DM') IS NULL
    EXEC(N'CREATE DATABASE [PlazaVea_DM]');
GO
USE [PlazaVea_DM];
GO
IF DB_NAME() <> N'PlazaVea_DM'
BEGIN
    RAISERROR(N'No se pudo abrir PlazaVea_DM.', 16, 1);
    SET NOEXEC ON;
END;
GO
/* =============================================================
   DATA WAREHOUSE: MODELO ESTRELLA, TOTALMENTE CONECTADO CON FK.

            DimFecha -----------+
            DimSucursal --------+
            DimProducto --------+
            DimCliente ---------+--- FactVentas (GRANO: línea de venta)
            DimEmpleado --------+
            DimMetodoPago ------+
            DimCanal -----------+

            DimFecha, DimSucursal -> FactTraficoDiario
            DimFecha, DimSucursal -> FactContextoMensual
            DimFecha, DimSucursal, DimProducto -> FactInventarioActual

   En Power BI importar las tablas dbo.* con el asistente de SQL Server.
   No cruzar hechos entre sí directamente, solo a través de dimensiones.
   ============================================================= */
IF OBJECT_ID(N'dbo.DimFecha', N'U') IS NULL
CREATE TABLE dbo.DimFecha (
  id_fecha INT NOT NULL CONSTRAINT PK_DimFecha PRIMARY KEY,
  fecha DATE NOT NULL CONSTRAINT UQ_DimFecha_Fecha UNIQUE,
  anio SMALLINT NOT NULL,
  trimestre TINYINT NOT NULL,
  mes TINYINT NOT NULL,
  nombre_mes NVARCHAR(20) NOT NULL,
  anio_mes CHAR(7) NOT NULL,
  dia TINYINT NOT NULL,
  dia_semana TINYINT NOT NULL,
  es_fin_de_semana BIT NOT NULL,
  es_quincena BIT NOT NULL
);
IF OBJECT_ID(N'dbo.DimSucursal', N'U') IS NULL
CREATE TABLE dbo.DimSucursal (
  id_sucursal INT NOT NULL CONSTRAINT PK_DimSucursal PRIMARY KEY,
  sucursal NVARCHAR(110) NOT NULL,
  distrito NVARCHAR(70) NOT NULL,
  provincia NVARCHAR(70) NOT NULL,
  departamento NVARCHAR(70) NOT NULL,
  perfil_zona NVARCHAR(65) NOT NULL,
  categoria_favorita_1 NVARCHAR(80) NOT NULL,
  categoria_favorita_2 NVARCHAR(80) NOT NULL
);
IF OBJECT_ID(N'dbo.DimProducto', N'U') IS NULL
CREATE TABLE dbo.DimProducto (
  id_producto INT NOT NULL CONSTRAINT PK_DimProducto PRIMARY KEY,
  sku VARCHAR(12) NOT NULL,
  producto NVARCHAR(160) NOT NULL,
  marca NVARCHAR(60) NOT NULL,
  categoria NVARCHAR(80) NOT NULL,
  seccion NVARCHAR(60) NOT NULL,
  presentacion NVARCHAR(30) NOT NULL,
  proveedor NVARCHAR(110) NOT NULL,
  precio_referencia DECIMAL(12,2) NOT NULL,
  costo_referencia DECIMAL(12,2) NOT NULL
);
IF OBJECT_ID(N'dbo.DimCliente', N'U') IS NULL
CREATE TABLE dbo.DimCliente (
  id_cliente INT NOT NULL CONSTRAINT PK_DimCliente PRIMARY KEY,
  dni_ficticio CHAR(8) NOT NULL,
  nombres NVARCHAR(110) NOT NULL,
  apellidos NVARCHAR(120) NOT NULL,
  fecha_nacimiento DATE NOT NULL,
  origen_nombre VARCHAR(10) NOT NULL,
  fecha_registro DATE NOT NULL
);
IF OBJECT_ID(N'dbo.DimEmpleado', N'U') IS NULL
CREATE TABLE dbo.DimEmpleado (
  id_empleado INT NOT NULL CONSTRAINT PK_DimEmpleado PRIMARY KEY,
  dni_ficticio CHAR(8) NOT NULL,
  nombres NVARCHAR(110) NOT NULL,
  apellidos NVARCHAR(120) NOT NULL,
  fecha_nacimiento DATE NOT NULL,
  cargo NVARCHAR(45) NOT NULL,
  fecha_ingreso DATE NOT NULL
);
IF OBJECT_ID(N'dbo.DimMetodoPago', N'U') IS NULL
CREATE TABLE dbo.DimMetodoPago (
  id_metodo_pago INT NOT NULL CONSTRAINT PK_DimMetodoPago PRIMARY KEY,
  metodo NVARCHAR(35) NOT NULL
);
IF OBJECT_ID(N'dbo.DimCanal', N'U') IS NULL
CREATE TABLE dbo.DimCanal (
  id_canal INT NOT NULL CONSTRAINT PK_DimCanal PRIMARY KEY,
  canal NVARCHAR(35) NOT NULL
);
IF OBJECT_ID(N'dbo.FactVentas', N'U') IS NULL
CREATE TABLE dbo.FactVentas (
  id_detalle BIGINT NOT NULL CONSTRAINT PK_FactVentas PRIMARY KEY,
  id_venta BIGINT NOT NULL,
  id_fecha INT NOT NULL CONSTRAINT FK_FactVentas_Fecha REFERENCES dbo.DimFecha(id_fecha),
  id_sucursal INT NOT NULL CONSTRAINT FK_FactVentas_Sucursal REFERENCES dbo.DimSucursal(id_sucursal),
  id_producto INT NOT NULL CONSTRAINT FK_FactVentas_Producto REFERENCES dbo.DimProducto(id_producto),
  id_cliente INT NOT NULL CONSTRAINT FK_FactVentas_Cliente REFERENCES dbo.DimCliente(id_cliente),
  id_empleado INT NOT NULL CONSTRAINT FK_FactVentas_Empleado REFERENCES dbo.DimEmpleado(id_empleado),
  id_metodo_pago INT NOT NULL CONSTRAINT FK_FactVentas_Pago REFERENCES dbo.DimMetodoPago(id_metodo_pago),
  id_canal INT NOT NULL CONSTRAINT FK_FactVentas_Canal REFERENCES dbo.DimCanal(id_canal),
  cantidad INT NOT NULL,
  precio_lista_unitario DECIMAL(12,2) NOT NULL,
  precio_neto_unitario DECIMAL(12,2) NOT NULL,
  descuento_pct DECIMAL(4,2) NOT NULL,
  venta_bruta DECIMAL(16,2) NOT NULL,
  descuento_total DECIMAL(16,2) NOT NULL,
  venta_neta DECIMAL(16,2) NOT NULL,
  costo_total DECIMAL(16,2) NOT NULL,
  margen_bruto DECIMAL(16,2) NOT NULL
);
IF OBJECT_ID(N'dbo.FactTraficoDiario', N'U') IS NULL
CREATE TABLE dbo.FactTraficoDiario (
  id_fecha INT NOT NULL REFERENCES dbo.DimFecha(id_fecha),
  id_sucursal INT NOT NULL REFERENCES dbo.DimSucursal(id_sucursal),
  visitantes INT NOT NULL,
  compras INT NOT NULL,
  CONSTRAINT PK_FactTraficoDiario PRIMARY KEY(id_fecha,id_sucursal)
);
IF OBJECT_ID(N'dbo.FactContextoMensual', N'U') IS NULL
CREATE TABLE dbo.FactContextoMensual (
  id_fecha INT NOT NULL REFERENCES dbo.DimFecha(id_fecha),
  id_sucursal INT NOT NULL REFERENCES dbo.DimSucursal(id_sucursal),
  indice_precio DECIMAL(6,3) NOT NULL,
  quiebre_stock_pct DECIMAL(5,3) NOT NULL,
  demora_proveedor_dias INT NOT NULL,
  promociones_pct DECIMAL(5,2) NOT NULL,
  indice_competencia DECIMAL(5,2) NOT NULL,
  tasa_conversion_esperada DECIMAL(5,3) NOT NULL,
  CONSTRAINT PK_FactContextoMensual PRIMARY KEY(id_fecha,id_sucursal)
);
IF OBJECT_ID(N'dbo.FactInventarioActual', N'U') IS NULL
CREATE TABLE dbo.FactInventarioActual (
  id_fecha INT NOT NULL REFERENCES dbo.DimFecha(id_fecha),
  id_sucursal INT NOT NULL REFERENCES dbo.DimSucursal(id_sucursal),
  id_producto INT NOT NULL REFERENCES dbo.DimProducto(id_producto),
  stock_actual INT NOT NULL,
  stock_minimo INT NOT NULL,
  CONSTRAINT PK_FactInventarioActual PRIMARY KEY(id_sucursal,id_producto)
);
GO



IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FactVentas') AND name=N'IX_FactVentas_FechaSucursal')
CREATE INDEX IX_FactVentas_FechaSucursal ON dbo.FactVentas(id_fecha,id_sucursal)
 INCLUDE(venta_neta,cantidad,margen_bruto,id_venta);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FactVentas') AND name=N'IX_FactVentas_SucursalProducto')
CREATE INDEX IX_FactVentas_SucursalProducto ON dbo.FactVentas(id_sucursal,id_producto)
 INCLUDE(venta_neta,cantidad,margen_bruto);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FactVentas') AND name=N'IX_FactVentas_Cliente')
CREATE INDEX IX_FactVentas_Cliente ON dbo.FactVentas(id_cliente);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FactVentas') AND name=N'IX_FactVentas_Pago')
CREATE INDEX IX_FactVentas_Pago ON dbo.FactVentas(id_metodo_pago);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FactVentas') AND name=N'IX_FactVentas_Canal')
CREATE INDEX IX_FactVentas_Canal ON dbo.FactVentas(id_canal);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FactVentas') AND name=N'IX_FactVentas_Empleado')
CREATE INDEX IX_FactVentas_Empleado ON dbo.FactVentas(id_empleado);
GO





SET NOEXEC OFF;
GO
