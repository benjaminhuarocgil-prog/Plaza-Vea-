-- PLAZAVEA SIMULADO BI | SQL SERVER
-- Abre este archivo completo en SSMS y presiona F5.

-- 1. Crear la base si hace falta
/*
    PLAZAVEA SIMULADO - PROYECTO ACADÉMICO 2025 - OCTUBRE 2026
    Destino: Microsoft SQL Server (SSMS 22 es el editor, compatible con motores SQL Server 2017+)
    Datos totalmente SINTÉTICOS. NO son datos reales de plazaVea ni de personas reales.
    Todos los nombres comerciales, locales y supuestos de negocio son de SIMULACIÓN.
    NOTA PRIVACIDAD: documentos de identidad de 8 dígitos CON FORMATO DE DNI,
    generados matemáticamente, SIN consultar a RENIEC ni certificar que no estén asignados.
    No usar como DNI real, ni contactar a terceros basándose en esta muestra.

    Contiene:
      dbo -> fuentes relacionales, 18 tiendas, 20 categorías, 1300 productos,
             6500 clientes, 270 empleados, ventas (generadas según tráfico
             y tasas de conversión), detalles, abastecimiento y stocks.
      dw  -> modelo ESTRELLA con dimensiones y hechos enlazados mediante FK.
      bi  -> vistas para Power BI y exportación a Databricks.
      dbo.HipotesisNegocio -> historias de diagnóstico incorporadas al modelo.
    El script crea la base si falta y reutiliza la existente.
    La cantidad de ventas no es uniforme por local, fecha, producto ni canal.
*/
USE [master];
GO
IF DB_ID(N'plazaveasimulacionbi') IS NULL
    EXEC(N'CREATE DATABASE [plazaveasimulacionbi]');
GO
USE [plazaveasimulacionbi];
GO

IF DB_NAME() <> N'plazaveasimulacionbi'
BEGIN
    RAISERROR(N'Abre o crea plazaveasimulacionbi antes de continuar.',16,1);
    SET NOEXEC ON;
END;
GO

-- 2. Crear las tablas operacionales
IF SCHEMA_ID(N'dw') IS NULL EXEC(N'CREATE SCHEMA dw');
IF SCHEMA_ID(N'bi') IS NULL EXEC(N'CREATE SCHEMA bi');
GO

IF OBJECT_ID(N'dbo.Categoria', N'U') IS NULL
CREATE TABLE dbo.Categoria (
  id_categoria INT NOT NULL CONSTRAINT PK_Categoria PRIMARY KEY,
  nombre NVARCHAR(80) NOT NULL,
  seccion NVARCHAR(60) NOT NULL,
  precio_por_unidad DECIMAL(10,2) NOT NULL CHECK (precio_por_unidad>0),
  CONSTRAINT UQ_Categoria_Nombre UNIQUE(nombre)
);
IF OBJECT_ID(N'dbo.Proveedor', N'U') IS NULL
CREATE TABLE dbo.Proveedor (
  id_proveedor INT NOT NULL CONSTRAINT PK_Proveedor PRIMARY KEY,
  razon_social NVARCHAR(110) NOT NULL,
  correo NVARCHAR(120) NOT NULL,
  CONSTRAINT UQ_Proveedor_Razon UNIQUE(razon_social)
);
IF OBJECT_ID(N'dbo.Sucursal', N'U') IS NULL
CREATE TABLE dbo.Sucursal (
  id_sucursal INT NOT NULL CONSTRAINT PK_Sucursal PRIMARY KEY,
  nombre NVARCHAR(110) NOT NULL,
  distrito NVARCHAR(70) NOT NULL,
  provincia NVARCHAR(70) NOT NULL,
  departamento NVARCHAR(70) NOT NULL,
  perfil_zona NVARCHAR(65) NOT NULL,
  trafico_base_diario INT NOT NULL CHECK(trafico_base_diario>0),
  conversion_base DECIMAL(5,3) NOT NULL CHECK(conversion_base BETWEEN 0 AND 1),
  factor_precio_base DECIMAL(6,3) NOT NULL CHECK(factor_precio_base>0),
  competencia_base DECIMAL(5,2) NOT NULL CHECK(competencia_base>0),
  quiebre_base DECIMAL(5,3) NOT NULL CHECK(quiebre_base BETWEEN 0 AND 1),
  demora_base_dias INT NOT NULL CHECK(demora_base_dias>=0),
  promo_base_pct INT NOT NULL CHECK(promo_base_pct BETWEEN 0 AND 100),
  categoria_preferida_1 INT NOT NULL REFERENCES dbo.Categoria(id_categoria),
  categoria_preferida_2 INT NOT NULL REFERENCES dbo.Categoria(id_categoria),
  CONSTRAINT CK_Sucursal_CatDistintas CHECK(categoria_preferida_1<>categoria_preferida_2)
);
IF OBJECT_ID(N'dbo.Producto', N'U') IS NULL
CREATE TABLE dbo.Producto (
  id_producto INT NOT NULL CONSTRAINT PK_Producto PRIMARY KEY,
  sku VARCHAR(12) NOT NULL CONSTRAINT UQ_Producto_SKU UNIQUE,
  id_categoria INT NOT NULL REFERENCES dbo.Categoria(id_categoria),
  id_proveedor INT NOT NULL REFERENCES dbo.Proveedor(id_proveedor),
  marca NVARCHAR(60) NOT NULL,
  descripcion NVARCHAR(160) NOT NULL,
  presentacion NVARCHAR(30) NOT NULL,
  precio_referencia DECIMAL(12,2) NOT NULL CHECK(precio_referencia>0),
  costo_unitario DECIMAL(12,2) NOT NULL CHECK(costo_unitario>0)
);
IF OBJECT_ID(N'dbo.Cliente', N'U') IS NULL
CREATE TABLE dbo.Cliente (
  id_cliente INT NOT NULL CONSTRAINT PK_Cliente PRIMARY KEY,
  dni CHAR(8) NOT NULL UNIQUE,
  nombres NVARCHAR(110) NOT NULL,
  apellidos NVARCHAR(120) NOT NULL,
  fecha_nacimiento DATE NOT NULL,
  origen_nombre VARCHAR(10) NOT NULL CHECK(origen_nombre IN ('ES','EN')),
  celular_ficticio CHAR(9) NOT NULL,
  email_ficticio VARCHAR(80) NOT NULL CONSTRAINT UQ_Cliente_EmailFicticio UNIQUE,
  fecha_registro DATE NOT NULL,
  CONSTRAINT CK_Cliente_DNI CHECK(dni NOT LIKE '%[^0-9]%' AND LEN(dni)=8)
);
IF OBJECT_ID(N'dbo.Empleado', N'U') IS NULL
CREATE TABLE dbo.Empleado (
  id_empleado INT NOT NULL CONSTRAINT PK_Empleado PRIMARY KEY,
  id_sucursal INT NOT NULL REFERENCES dbo.Sucursal(id_sucursal),
  dni CHAR(8) NOT NULL UNIQUE,
  nombres NVARCHAR(110) NOT NULL,
  apellidos NVARCHAR(120) NOT NULL,
  fecha_nacimiento DATE NOT NULL,
  origen_nombre VARCHAR(10) NOT NULL CHECK(origen_nombre IN ('ES','EN')),
  cargo NVARCHAR(45) NOT NULL,
  sueldo_mensual DECIMAL(10,2) NOT NULL CHECK(sueldo_mensual>0),
  fecha_ingreso DATE NOT NULL,
  CONSTRAINT UQ_Empleado_Sucursal UNIQUE(id_empleado,id_sucursal),
  CONSTRAINT CK_Empleado_DNI CHECK(dni NOT LIKE '%[^0-9]%' AND LEN(dni)=8),
  CONSTRAINT CK_Empleado_EdadIngreso CHECK(fecha_ingreso >= DATEADD(YEAR,18,fecha_nacimiento))
);
IF OBJECT_ID(N'dbo.MetodoPago', N'U') IS NULL
CREATE TABLE dbo.MetodoPago (
  id_metodo_pago INT NOT NULL PRIMARY KEY,
  metodo NVARCHAR(35) NOT NULL UNIQUE
);
IF OBJECT_ID(N'dbo.CanalVenta', N'U') IS NULL
CREATE TABLE dbo.CanalVenta (
  id_canal INT NOT NULL PRIMARY KEY,
  canal NVARCHAR(35) NOT NULL UNIQUE
);
IF OBJECT_ID(N'dbo.ContextoSucursalMes', N'U') IS NULL
CREATE TABLE dbo.ContextoSucursalMes (
  id_sucursal INT NOT NULL REFERENCES dbo.Sucursal(id_sucursal),
  mes DATE NOT NULL,
  indice_precio DECIMAL(6,3) NOT NULL CHECK(indice_precio>0),
  quiebre_stock_pct DECIMAL(5,3) NOT NULL CHECK(quiebre_stock_pct BETWEEN 0 AND 1),
  demora_proveedor_dias INT NOT NULL CHECK(demora_proveedor_dias>=0),
  promociones_pct DECIMAL(5,2) NOT NULL CHECK(promociones_pct BETWEEN 0 AND 100),
  indice_competencia DECIMAL(5,2) NOT NULL CHECK(indice_competencia>0),
  tasa_conversion_esperada DECIMAL(5,3) NOT NULL CHECK(tasa_conversion_esperada BETWEEN 0 AND 1),
  CONSTRAINT PK_ContextoSucursalMes PRIMARY KEY(id_sucursal,mes),
  CONSTRAINT CK_Contexto_MesInicio CHECK(DAY(mes)=1)
);
IF OBJECT_ID(N'dbo.TraficoDiario', N'U') IS NULL
CREATE TABLE dbo.TraficoDiario (
  id_sucursal INT NOT NULL REFERENCES dbo.Sucursal(id_sucursal),
  fecha DATE NOT NULL,
  visitantes INT NOT NULL CHECK(visitantes>=0),
  cantidad_ventas INT NOT NULL CHECK(cantidad_ventas>=0),
  CONSTRAINT PK_TraficoDiario PRIMARY KEY(id_sucursal,fecha),
  CONSTRAINT CK_Trafico_Conversion CHECK(cantidad_ventas<=visitantes)
);
IF OBJECT_ID(N'dbo.Venta', N'U') IS NULL
CREATE TABLE dbo.Venta (
  id_venta BIGINT NOT NULL CONSTRAINT PK_Venta PRIMARY KEY,
  fecha_hora DATETIME2(0) NOT NULL,
  id_sucursal INT NOT NULL REFERENCES dbo.Sucursal(id_sucursal),
  id_cliente INT NOT NULL REFERENCES dbo.Cliente(id_cliente),
  id_empleado INT NOT NULL,
  id_metodo_pago INT NOT NULL REFERENCES dbo.MetodoPago(id_metodo_pago),
  id_canal INT NOT NULL REFERENCES dbo.CanalVenta(id_canal),
  total_venta DECIMAL(16,2) NOT NULL DEFAULT(0) CHECK(total_venta>=0),
  CONSTRAINT FK_Venta_EmpleadoSucursal FOREIGN KEY(id_empleado,id_sucursal)
    REFERENCES dbo.Empleado(id_empleado,id_sucursal)
);
IF OBJECT_ID(N'dbo.DetalleVenta', N'U') IS NULL
CREATE TABLE dbo.DetalleVenta (
  id_detalle BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DetalleVenta PRIMARY KEY,
  id_venta BIGINT NOT NULL REFERENCES dbo.Venta(id_venta),
  linea TINYINT NOT NULL CHECK(linea BETWEEN 1 AND 4),
  id_producto INT NOT NULL REFERENCES dbo.Producto(id_producto),
  cantidad INT NOT NULL CHECK(cantidad>0),
  precio_lista_unitario DECIMAL(12,2) NOT NULL CHECK(precio_lista_unitario>0),
  descuento_pct DECIMAL(4,2) NOT NULL CHECK(descuento_pct BETWEEN 0 AND 1),
  precio_neto_unitario DECIMAL(12,2) NOT NULL CHECK(precio_neto_unitario>0),
  costo_unitario DECIMAL(12,2) NOT NULL CHECK(costo_unitario>0),
  subtotal_bruto DECIMAL(16,2) NOT NULL,
  importe_descuento DECIMAL(16,2) NOT NULL,
  total_linea DECIMAL(16,2) NOT NULL,
  costo_linea DECIMAL(16,2) NOT NULL,
  margen_linea DECIMAL(16,2) NOT NULL,
  CONSTRAINT UQ_DetalleVenta_Linea UNIQUE(id_venta,linea),
  CONSTRAINT CK_Detalle_Cuadre CHECK(ABS(subtotal_bruto - importe_descuento - total_linea)<0.011)
);
IF OBJECT_ID(N'dbo.AbastecimientoMes', N'U') IS NULL
CREATE TABLE dbo.AbastecimientoMes (
  id_sucursal INT NOT NULL,
  mes DATE NOT NULL,
  id_categoria INT NOT NULL REFERENCES dbo.Categoria(id_categoria),
  pedidos_generados INT NOT NULL CHECK(pedidos_generados>=0),
  pedidos_atrasados INT NOT NULL CHECK(pedidos_atrasados>=0),
  unidades_no_entregadas INT NOT NULL CHECK(unidades_no_entregadas>=0),
  CONSTRAINT PK_AbastecimientoMes PRIMARY KEY(id_sucursal,mes,id_categoria),
  CONSTRAINT FK_Abastecimiento_Contexto FOREIGN KEY(id_sucursal,mes)
    REFERENCES dbo.ContextoSucursalMes(id_sucursal,mes),
  CONSTRAINT CK_Abastecimiento_Valores CHECK(pedidos_atrasados<=pedidos_generados)
);
IF OBJECT_ID(N'dbo.InventarioActual', N'U') IS NULL
CREATE TABLE dbo.InventarioActual (
  id_sucursal INT NOT NULL REFERENCES dbo.Sucursal(id_sucursal),
  id_producto INT NOT NULL REFERENCES dbo.Producto(id_producto),
  fecha_corte DATE NOT NULL,
  stock_actual INT NOT NULL CHECK(stock_actual>=0),
  stock_minimo INT NOT NULL CHECK(stock_minimo>=0),
  CONSTRAINT PK_InventarioActual PRIMARY KEY(id_sucursal,id_producto)
);
IF OBJECT_ID(N'dbo.HipotesisNegocio', N'U') IS NULL
CREATE TABLE dbo.HipotesisNegocio (
  id_hipotesis INT NOT NULL PRIMARY KEY,
  id_sucursal INT NOT NULL REFERENCES dbo.Sucursal(id_sucursal),
  desde DATE NOT NULL,
  hasta DATE NOT NULL,
  problema_simulado NVARCHAR(160) NOT NULL,
  variable_disparadora NVARCHAR(140) NOT NULL,
  efecto_esperado NVARCHAR(200) NOT NULL,
  accion_propuesta NVARCHAR(200) NOT NULL,
  CONSTRAINT CK_Hipotesis_Fechas CHECK(desde<=hasta)
);
GO

-- 3. Cargar la muestra inicial cuando la base esté vacía
CREATE OR ALTER PROCEDURE dbo.usp_CargarDatosInicialesPlazaVea
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET DATEFIRST 1;
    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @bloqueo int;
        EXEC @bloqueo = sys.sp_getapplock @Resource=N'PlazaVea_CargaInicial',
            @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=60000;
        IF @bloqueo < 0
            THROW 51302, N'Hay otra carga en curso. Vuelve a intentarlo.', 1;

    IF NOT EXISTS (SELECT 1 FROM sys.extended_properties
                   WHERE class=0 AND name=N'PlazaVeaCargaInicial')
    BEGIN
        IF EXISTS (SELECT 1 FROM dbo.Categoria)
        OR EXISTS (SELECT 1 FROM dbo.Proveedor)
        OR EXISTS (SELECT 1 FROM dbo.Sucursal)
        OR EXISTS (SELECT 1 FROM dbo.Producto)
        OR EXISTS (SELECT 1 FROM dbo.Cliente)
        OR EXISTS (SELECT 1 FROM dbo.Empleado)
        OR EXISTS (SELECT 1 FROM dbo.MetodoPago)
        OR EXISTS (SELECT 1 FROM dbo.CanalVenta)
        OR EXISTS (SELECT 1 FROM dbo.ContextoSucursalMes)
        OR EXISTS (SELECT 1 FROM dbo.TraficoDiario)
        OR EXISTS (SELECT 1 FROM dbo.Venta)
        OR EXISTS (SELECT 1 FROM dbo.DetalleVenta)
        OR EXISTS (SELECT 1 FROM dbo.AbastecimientoMes)
        OR EXISTS (SELECT 1 FROM dbo.InventarioActual)
        OR EXISTS (SELECT 1 FROM dbo.HipotesisNegocio)
            PRINT N'Se conservaron los datos existentes.';
        ELSE
        BEGIN
INSERT INTO dbo.Categoria(id_categoria,nombre,seccion,precio_por_unidad) VALUES
  (1, N'Arroz y cereales', N'Abarrotes', 7.8),
  (2, N'Aceites y condimentos', N'Abarrotes', 10.9),
  (3, N'Pastas y harinas', N'Abarrotes', 7.9),
  (4, N'Conservas', N'Abarrotes', 22.8),
  (5, N'Galletas y snacks', N'Abarrotes', 23.8),
  (6, N'Gaseosas y energéticas', N'Bebidas', 7.8),
  (7, N'Agua y jugos', N'Bebidas', 6.5),
  (8, N'Lácteos', N'Frescos', 10.5),
  (9, N'Embutidos', N'Frescos', 34.0),
  (10, N'Carnes y pescados', N'Frescos', 30.0),
  (11, N'Frutas y verduras', N'Frescos', 9.8),
  (12, N'Panadería', N'Frescos', 16.0),
  (13, N'Congelados', N'Congelados', 25.0),
  (14, N'Cuidado personal', N'Cuidado personal', 10.8),
  (15, N'Limpieza del hogar', N'Hogar', 11.0),
  (16, N'Papel e higiene del hogar', N'Hogar', 3.0),
  (17, N'Bebés', N'Bebés', 5.4),
  (18, N'Mascotas', N'Mascotas', 17.0),
  (19, N'Café y desayunos', N'Abarrotes', 30.0),
  (20, N'Dulces y chocolates', N'Abarrotes', 30.0);


INSERT INTO dbo.Proveedor(id_proveedor,razon_social,correo) VALUES
  (1, N'Distribuidora Costa Norte', N'proveedor01@ejemplo.invalid'),
  (2, N'Logística Andina del Sur', N'proveedor02@ejemplo.invalid'),
  (3, N'Abastos Valle Claro', N'proveedor03@ejemplo.invalid'),
  (4, N'Consorcio Despensa Perú', N'proveedor04@ejemplo.invalid'),
  (5, N'Comercializadora Horizonte', N'proveedor05@ejemplo.invalid'),
  (6, N'Distribuciones Río Verde', N'proveedor06@ejemplo.invalid'),
  (7, N'Suministros Casa Nueva', N'proveedor07@ejemplo.invalid'),
  (8, N'Mercadería Santa Rosa', N'proveedor08@ejemplo.invalid'),
  (9, N'Grupo Mayorista El Pinar', N'proveedor09@ejemplo.invalid'),
  (10, N'Alimentos Sierra Dorada', N'proveedor10@ejemplo.invalid'),
  (11, N'Red Comercial del Pacífico', N'proveedor11@ejemplo.invalid'),
  (12, N'Proveedoras Ruta Norte', N'proveedor12@ejemplo.invalid'),
  (13, N'Andes Supply Perú', N'proveedor13@ejemplo.invalid'),
  (14, N'Abastos Puerto Azul', N'proveedor14@ejemplo.invalid'),
  (15, N'Distribuidora Nueva Cosecha', N'proveedor15@ejemplo.invalid'),
  (16, N'Consumo y Hogar del Sol', N'proveedor16@ejemplo.invalid'),
  (17, N'Central Agrícola Campoverde', N'proveedor17@ejemplo.invalid'),
  (18, N'Almacenes Río Seco', N'proveedor18@ejemplo.invalid'),
  (19, N'Mayorista Chaska', N'proveedor19@ejemplo.invalid'),
  (20, N'Servicios Logísticos Cayma', N'proveedor20@ejemplo.invalid'),
  (21, N'Suministros Trigal Sur', N'proveedor21@ejemplo.invalid'),
  (22, N'Central Regional Los Robles', N'proveedor22@ejemplo.invalid'),
  (23, N'Distribuciones Litoral', N'proveedor23@ejemplo.invalid'),
  (24, N'Comercial del Altiplano', N'proveedor24@ejemplo.invalid'),
  (25, N'Logística Mercantil Sol Naciente', N'proveedor25@ejemplo.invalid');


INSERT INTO dbo.Sucursal(id_sucursal,nombre,distrito,provincia,departamento,perfil_zona,trafico_base_diario,conversion_base,factor_precio_base,competencia_base,quiebre_base,demora_base_dias,promo_base_pct,categoria_preferida_1,categoria_preferida_2) VALUES
  (1, N'plazaVea Simulado San Miguel', N'San Miguel', N'Lima', N'Lima', N'Urbana mixta', 59, 0.34, 1.04, 1.08, 0.045, 2, 18, 6, 8),
  (2, N'plazaVea Simulado Miraflores', N'Miraflores', N'Lima', N'Lima', N'Comercial premium', 55, 0.4, 1.16, 1.12, 0.03, 1, 15, 14, 8),
  (3, N'plazaVea Simulado Surco', N'Santiago de Surco', N'Lima', N'Lima', N'Residencial', 66, 0.39, 1.12, 1.09, 0.035, 2, 14, 10, 7),
  (4, N'plazaVea Simulado Los Olivos', N'Los Olivos', N'Lima', N'Lima', N'Popular comercial', 79, 0.36, 1.0, 1.08, 0.05, 3, 20, 1, 7),
  (5, N'plazaVea Simulado San Juan de Lurigancho', N'San Juan de Lurigancho', N'Lima', N'Lima', N'Popular sensible al precio', 90, 0.28, 1.05, 1.22, 0.08, 4, 12, 1, 5),
  (6, N'plazaVea Simulado San Martín de Porres', N'San Martín de Porres', N'Lima', N'Lima', N'Urbana mixta', 73, 0.34, 1.01, 1.15, 0.06, 3, 16, 3, 13),
  (7, N'plazaVea Simulado Ate', N'Ate', N'Lima', N'Lima', N'Industrial residencial', 69, 0.33, 1.02, 1.12, 0.07, 4, 15, 10, 15),
  (8, N'plazaVea Simulado Villa El Salvador', N'Villa El Salvador', N'Lima', N'Lima', N'Popular sensible al precio', 72, 0.3, 1.06, 1.2, 0.08, 4, 11, 1, 16),
  (9, N'plazaVea Simulado Callao', N'Callao', N'Callao', N'Callao', N'Portuaria comercial', 68, 0.33, 1.02, 1.14, 0.07, 4, 18, 7, 13),
  (10, N'plazaVea Simulado Puente Piedra', N'Puente Piedra', N'Lima', N'Lima', N'Popular emergente', 70, 0.31, 1.03, 1.17, 0.065, 3, 14, 5, 2),
  (11, N'plazaVea Simulado Independencia', N'Independencia', N'Lima', N'Lima', N'Comercial de tránsito', 64, 0.36, 0.99, 1.1, 0.04, 2, 24, 6, 14),
  (12, N'plazaVea Simulado Comas', N'Comas', N'Lima', N'Lima', N'Popular comercial', 80, 0.35, 1.01, 1.13, 0.06, 3, 19, 3, 18),
  (13, N'plazaVea Simulado Chiclayo', N'Chiclayo', N'Chiclayo', N'Lambayeque', N'Regional norte', 76, 0.38, 0.98, 1.09, 0.05, 2, 19, 7, 10),
  (14, N'plazaVea Simulado Trujillo', N'Trujillo', N'Trujillo', N'La Libertad', N'Regional norte', 70, 0.37, 1.0, 1.1, 0.045, 2, 17, 6, 11),
  (15, N'plazaVea Simulado Piura', N'Piura', N'Piura', N'Piura', N'Regional sensible al precio', 67, 0.32, 1.06, 1.2, 0.08, 4, 9, 7, 17),
  (16, N'plazaVea Simulado Arequipa', N'Arequipa', N'Arequipa', N'Arequipa', N'Regional consolidada', 73, 0.41, 1.05, 1.1, 0.03, 2, 17, 10, 19),
  (17, N'plazaVea Simulado Huancayo', N'Huancayo', N'Huancayo', N'Junín', N'Regional andina', 54, 0.38, 0.97, 1.05, 0.06, 4, 17, 1, 19),
  (18, N'plazaVea Simulado Cusco', N'Cusco', N'Cusco', N'Cusco', N'Regional turística', 60, 0.37, 1.08, 1.15, 0.06, 3, 16, 19, 11);


INSERT INTO dbo.MetodoPago(id_metodo_pago,metodo) VALUES (1,N'Efectivo'),(2,N'Tarjeta');
INSERT INTO dbo.CanalVenta(id_canal,canal) VALUES (1,N'Tienda física'),(2,N'Recojo en tienda'),(3,N'Delivery');


/* TABLA TEMPORAL: enteros 0..99 999, útil para todos los INSERT set-based.
   Sin WHILE por cada fila ni datos externos; puede tardar dependiendo del equipo. */
CREATE TABLE #Digito(d INT NOT NULL PRIMARY KEY);
INSERT INTO #Digito(d) VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);
CREATE TABLE #Numero(n INT NOT NULL PRIMARY KEY);
INSERT INTO #Numero(n)
SELECT a.d + 10*b.d + 100*c.d + 1000*d.d + 10000*e.d
FROM #Digito a CROSS JOIN #Digito b CROSS JOIN #Digito c
CROSS JOIN #Digito d CROSS JOIN #Digito e;

CREATE TABLE #LineaProducto(
 id_categoria INT NOT NULL, linea INT NOT NULL, descripcion NVARCHAR(90) NOT NULL,
 marca NVARCHAR(60) NOT NULL, unidad CHAR(1) NOT NULL,
 PRIMARY KEY(id_categoria,linea));


INSERT INTO #LineaProducto(id_categoria,linea,descripcion,marca,unidad) VALUES
  (1, 1, N'Arroz extra', N'Campo Claro', N'S'),
  (1, 2, N'Avena tradicional', N'Alto Valle', N'S'),
  (1, 3, N'Quinua blanca', N'Andes Verde', N'S'),
  (1, 4, N'Lenteja seleccionada', N'La Cosecha', N'S'),
  (1, 5, N'Cereal de maíz', N'Mi Despensa', N'S'),
  (2, 1, N'Aceite vegetal', N'Costa Dorada', N'L'),
  (2, 2, N'Aceite de oliva', N'Olivar Sur', N'L'),
  (2, 3, N'Vinagre blanco', N'Casa Norte', N'L'),
  (2, 4, N'Sal de mesa', N'Cumbre Blanca', N'S'),
  (2, 5, N'Orégano molido', N'Andes Verde', N'S'),
  (3, 1, N'Fideos spaghetti', N'Trigal', N'S'),
  (3, 2, N'Fideos codito', N'Trigal', N'S'),
  (3, 3, N'Harina sin preparar', N'Molino Claro', N'S'),
  (3, 4, N'Harina integral', N'Molino Claro', N'S'),
  (3, 5, N'Maicena', N'Valle Sur', N'S'),
  (4, 1, N'Atún en trozos', N'Mar Azul', N'S'),
  (4, 2, N'Sardinas en salsa', N'Mar Azul', N'S'),
  (4, 3, N'Arvejas en conserva', N'Huerta Viva', N'S'),
  (4, 4, N'Choclo en conserva', N'Huerta Viva', N'S'),
  (4, 5, N'Duraznos en almíbar', N'Dulce Sol', N'S'),
  (5, 1, N'Galletas de soda', N'Gusto Norte', N'S'),
  (5, 2, N'Galletas de vainilla', N'Dulce Sol', N'S'),
  (5, 3, N'Papas onduladas', N'Croki', N'S'),
  (5, 4, N'Chifles salados', N'Sabor Norte', N'S'),
  (5, 5, N'Maní tostado', N'Alto Valle', N'S'),
  (6, 1, N'Gaseosa cola', N'Burbuja', N'L'),
  (6, 2, N'Gaseosa naranja', N'Burbuja', N'L'),
  (6, 3, N'Gaseosa limón', N'Refresco', N'L'),
  (6, 4, N'Bebida energética', N'Impulso', N'L'),
  (6, 5, N'Ginger ale', N'Refresco', N'L'),
  (7, 1, N'Agua mineral sin gas', N'Fuente Clara', N'L'),
  (7, 2, N'Agua mineral con gas', N'Fuente Clara', N'L'),
  (7, 3, N'Jugo de naranja', N'Frutaviva', N'L'),
  (7, 4, N'Néctar de durazno', N'Frutaviva', N'L'),
  (7, 5, N'Té helado', N'Tierra Fresca', N'L'),
  (8, 1, N'Leche entera', N'Pradera', N'L'),
  (8, 2, N'Leche descremada', N'Pradera', N'L'),
  (8, 3, N'Yogur fresa', N'LácteoSol', N'L'),
  (8, 4, N'Queso fresco', N'Casa Granja', N'S'),
  (8, 5, N'Mantequilla sin sal', N'Casa Granja', N'S'),
  (9, 1, N'Jamón de pavo', N'Finca Sur', N'S'),
  (9, 2, N'Jamón inglés', N'Finca Sur', N'S'),
  (9, 3, N'Hot dog de pollo', N'Sabores del Campo', N'S'),
  (9, 4, N'Chorizo parrillero', N'Sabores del Campo', N'S'),
  (9, 5, N'Salchicha ahumada', N'Buen Corte', N'S'),
  (10, 1, N'Pollo trozado', N'Buen Corte', N'S'),
  (10, 2, N'Pechuga de pollo', N'Buen Corte', N'S'),
  (10, 3, N'Carne molida de res', N'Finca Sur', N'S'),
  (10, 4, N'Filete de pescado', N'Puerto Fresco', N'S'),
  (10, 5, N'Chuleta de cerdo', N'Finca Sur', N'S'),
  (11, 1, N'Manzana roja', N'Huerta Viva', N'S'),
  (11, 2, N'Plátano de seda', N'Huerta Viva', N'S'),
  (11, 3, N'Papa blanca', N'Campo Claro', N'S'),
  (11, 4, N'Tomate italiano', N'Campo Claro', N'S'),
  (11, 5, N'Zanahoria fresca', N'Andes Verde', N'S'),
  (12, 1, N'Pan integral', N'Horno de Casa', N'S'),
  (12, 2, N'Pan de molde blanco', N'Horno de Casa', N'S'),
  (12, 3, N'Tostada clásica', N'Trigal', N'S'),
  (12, 4, N'Bizcocho de vainilla', N'Dulce Sol', N'S'),
  (12, 5, N'Pan de hamburguesa', N'Horno de Casa', N'S'),
  (13, 1, N'Papas prefritas', N'Frío Rico', N'S'),
  (13, 2, N'Hamburguesa de pollo', N'Frío Rico', N'S'),
  (13, 3, N'Nuggets de pollo', N'Buen Corte', N'S'),
  (13, 4, N'Vegetales mixtos', N'Huerta Viva', N'S'),
  (13, 5, N'Pescado empanizado', N'Puerto Fresco', N'S'),
  (14, 1, N'Champú cabello normal', N'Brisa Natural', N'L'),
  (14, 2, N'Acondicionador hidratante', N'Brisa Natural', N'L'),
  (14, 3, N'Jabón líquido corporal', N'Piel Sana', N'L'),
  (14, 4, N'Cepillo dental suave', N'Sonrisa Clara', N'U'),
  (14, 5, N'Pasta dental familiar', N'Sonrisa Clara', N'U'),
  (15, 1, N'Detergente líquido', N'LimpioMax', N'L'),
  (15, 2, N'Lavavajillas líquido', N'Casa Norte', N'L'),
  (15, 3, N'Lejía desinfectante', N'LimpioMax', N'L'),
  (15, 4, N'Detergente en polvo', N'Casa Norte', N'S'),
  (15, 5, N'Limpiador multiuso en polvo', N'Brillo Hogar', N'S'),
  (16, 1, N'Papel higiénico doble hoja', N'Suave Hogar', N'U'),
  (16, 2, N'Servilletas', N'Suave Hogar', N'U'),
  (16, 3, N'Toallas de papel', N'Casa Norte', N'U'),
  (16, 4, N'Ambientador líquido', N'Brillo Hogar', N'L'),
  (16, 5, N'Desinfectante de superficies', N'Brillo Hogar', N'L'),
  (17, 1, N'Pañales talla M', N'Peque Mundo', N'U'),
  (17, 2, N'Pañales talla G', N'Peque Mundo', N'U'),
  (17, 3, N'Toallitas húmedas', N'Caricia', N'U'),
  (17, 4, N'Cereal infantil', N'Peque Mundo', N'S'),
  (17, 5, N'Leche de fórmula simulada', N'Caricia', N'S'),
  (18, 1, N'Alimento seco para perro', N'Mascotín', N'S'),
  (18, 2, N'Alimento seco para gato', N'Mascotín', N'S'),
  (18, 3, N'Galletas caninas', N'Huella Feliz', N'S'),
  (18, 4, N'Arena para gatos', N'Huella Feliz', N'S'),
  (18, 5, N'Comida húmeda para perro', N'Patitas', N'S'),
  (19, 1, N'Café molido', N'Cumbre Andina', N'S'),
  (19, 2, N'Café instantáneo', N'Cumbre Andina', N'S'),
  (19, 3, N'Chocolate en polvo', N'Dulce Sol', N'S'),
  (19, 4, N'Cacao puro', N'Alto Valle', N'S'),
  (19, 5, N'Bebida de avena', N'Pradera', N'L'),
  (20, 1, N'Chocolate con leche', N'Dulce Sol', N'S'),
  (20, 2, N'Chocolate amargo', N'Cumbre Andina', N'S'),
  (20, 3, N'Caramelos surtidos', N'Gusto Norte', N'S'),
  (20, 4, N'Gomitas frutales', N'Dulce Sol', N'S'),
  (20, 5, N'Bombones rellenos', N'Gusto Norte', N'S');


CREATE TABLE #Presentacion (
  unidad CHAR(1) NOT NULL, variante INT NOT NULL,
  texto NVARCHAR(30) NOT NULL, cantidad_equivalente DECIMAL(9,3) NOT NULL,
  CONSTRAINT PK_Presentacion PRIMARY KEY(unidad,variante)
);


INSERT INTO #Presentacion(unidad,variante,texto,cantidad_equivalente) VALUES
  (N'S', 1, N'100 g', 0.1),
  (N'S', 2, N'200 g', 0.2),
  (N'S', 3, N'250 g', 0.25),
  (N'S', 4, N'350 g', 0.35),
  (N'S', 5, N'400 g', 0.4),
  (N'S', 6, N'500 g', 0.5),
  (N'S', 7, N'750 g', 0.75),
  (N'S', 8, N'1 kg', 1),
  (N'S', 9, N'1.25 kg', 1.25),
  (N'S', 10, N'1.5 kg', 1.5),
  (N'S', 11, N'2 kg', 2),
  (N'S', 12, N'3 kg', 3),
  (N'S', 13, N'5 kg', 5),
  (N'L', 1, N'200 mL', 0.2),
  (N'L', 2, N'250 mL', 0.25),
  (N'L', 3, N'330 mL', 0.33),
  (N'L', 4, N'400 mL', 0.4),
  (N'L', 5, N'500 mL', 0.5),
  (N'L', 6, N'600 mL', 0.6),
  (N'L', 7, N'750 mL', 0.75),
  (N'L', 8, N'900 mL', 0.9),
  (N'L', 9, N'1 L', 1),
  (N'L', 10, N'1.25 L', 1.25),
  (N'L', 11, N'1.5 L', 1.5),
  (N'L', 12, N'2 L', 2),
  (N'L', 13, N'3 L', 3),
  (N'U', 1, N'1 und', 1),
  (N'U', 2, N'2 und', 2),
  (N'U', 3, N'3 und', 3),
  (N'U', 4, N'4 und', 4),
  (N'U', 5, N'5 und', 5),
  (N'U', 6, N'6 und', 6),
  (N'U', 7, N'8 und', 8),
  (N'U', 8, N'10 und', 10),
  (N'U', 9, N'12 und', 12),
  (N'U', 10, N'16 und', 16),
  (N'U', 11, N'20 und', 20),
  (N'U', 12, N'24 und', 24),
  (N'U', 13, N'30 und', 30);


/* 20 categorías x 5 líneas x 13 presentaciones = exactamente 1300 SKUs.
   Precios crecen con tamaño de presentación, marca y sección. */
INSERT INTO dbo.Producto
(id_producto,sku,id_categoria,id_proveedor,marca,descripcion,presentacion,precio_referencia,costo_unitario)
SELECT n.n, CONCAT('PV-',RIGHT(CONCAT('00000',n.n),5)), c.id_categoria,
       1 + ((n.n*11 + c.id_categoria*3)%25), l.marca,
       CONCAT(l.descripcion,N' ',l.marca,N' ',p.texto), p.texto,
       pr.precio_ref,
       CONVERT(DECIMAL(12,2),ROUND(pr.precio_ref * (0.61 + ((n.n*13)%17)/100.0),2))
FROM #Numero n
JOIN dbo.Categoria c ON c.id_categoria=1+((n.n-1)/65)
JOIN #LineaProducto l ON l.id_categoria=c.id_categoria
    AND l.linea=1+((n.n-1)%5)
JOIN #Presentacion p ON p.unidad=l.unidad AND p.variante=1+(((n.n-1)%65)/5)
CROSS APPLY(
  SELECT CONVERT(DECIMAL(12,2),ROUND(
         c.precio_por_unidad * p.cantidad_equivalente
         * (0.82 + l.linea * 0.065)
         * (0.98 + ((n.n*13)%9)/100.0),2)) AS precio_ref
) pr
WHERE n.n BETWEEN 1 AND 1300;


/* NOMBRES: 90% combinaciones hispanas / 10% anglosajonas.
   Los 6770 nombres y apellidos COMPLETOS son distintos gracias a una
   permutación afín inyectiva antes de separar las partes del nombre.
   Los DNI son ocho dígitos, NO secuenciales y únicos para TODO el conjunto. */
CREATE TABLE #NombreES(id INT IDENTITY(1,1) PRIMARY KEY, valor NVARCHAR(40) NOT NULL);
CREATE TABLE #ApellidoES(id INT IDENTITY(1,1) PRIMARY KEY, valor NVARCHAR(40) NOT NULL);
CREATE TABLE #NombreEN(id INT IDENTITY(1,1) PRIMARY KEY, valor NVARCHAR(40) NOT NULL);
CREATE TABLE #ApellidoEN(id INT IDENTITY(1,1) PRIMARY KEY, valor NVARCHAR(40) NOT NULL);


INSERT INTO #NombreES(valor) VALUES
  (N'José'),
  (N'María'),
  (N'Luis'),
  (N'Ana'),
  (N'Carlos'),
  (N'Rosa'),
  (N'Juan'),
  (N'Carmen'),
  (N'Jorge'),
  (N'Lucía'),
  (N'Pedro'),
  (N'Valeria'),
  (N'Miguel'),
  (N'Daniela'),
  (N'Fernando'),
  (N'Paola'),
  (N'Diego'),
  (N'Claudia'),
  (N'Ricardo'),
  (N'Sofía'),
  (N'Raúl'),
  (N'Carolina'),
  (N'Andrés'),
  (N'Gabriela'),
  (N'Alberto'),
  (N'Milagros'),
  (N'Víctor'),
  (N'Elena'),
  (N'César'),
  (N'Patricia'),
  (N'Sergio'),
  (N'Fiorella'),
  (N'Héctor'),
  (N'Adriana'),
  (N'Francisco'),
  (N'Alejandra'),
  (N'Manuel'),
  (N'Camila'),
  (N'Óscar'),
  (N'Mariana'),
  (N'Edgar'),
  (N'Nicole'),
  (N'Renato'),
  (N'Ximena'),
  (N'Cristian'),
  (N'Diana'),
  (N'Eduardo'),
  (N'Tatiana'),
  (N'Javier'),
  (N'Karla');


INSERT INTO #ApellidoES(valor) VALUES
  (N'García'),
  (N'Rodríguez'),
  (N'González'),
  (N'Fernández'),
  (N'López'),
  (N'Martínez'),
  (N'Pérez'),
  (N'Sánchez'),
  (N'Ramírez'),
  (N'Torres'),
  (N'Flores'),
  (N'Díaz'),
  (N'Vásquez'),
  (N'Castillo'),
  (N'Rojas'),
  (N'Mendoza'),
  (N'Quispe'),
  (N'Huamán'),
  (N'Chávez'),
  (N'Salazar'),
  (N'Vargas'),
  (N'Paredes'),
  (N'Córdova'),
  (N'Morales'),
  (N'Ruiz'),
  (N'Aguilar'),
  (N'Cruz'),
  (N'Reyes'),
  (N'Cabrera'),
  (N'Medina'),
  (N'Navarro'),
  (N'Espinoza'),
  (N'Cáceres'),
  (N'Valdivia'),
  (N'Campos'),
  (N'Gutiérrez'),
  (N'Peña'),
  (N'Ramos'),
  (N'Palomino'),
  (N'Tapia'),
  (N'Silva'),
  (N'Ortega'),
  (N'León'),
  (N'Arévalo'),
  (N'Benavides'),
  (N'Carrasco'),
  (N'Zevallos'),
  (N'Vera'),
  (N'Soto'),
  (N'Núñez'),
  (N'Calderón'),
  (N'Ayala'),
  (N'Villanueva'),
  (N'Delgado'),
  (N'Cotrina');


INSERT INTO #NombreEN(valor) VALUES
  (N'James'),
  (N'Emily'),
  (N'William'),
  (N'Olivia'),
  (N'Henry'),
  (N'Charlotte'),
  (N'Oliver'),
  (N'Grace'),
  (N'Ethan'),
  (N'Amelia'),
  (N'Noah'),
  (N'Chloe'),
  (N'Lucas'),
  (N'Lily'),
  (N'Mason'),
  (N'Sophie'),
  (N'Jack'),
  (N'Alice'),
  (N'Logan'),
  (N'Ella'),
  (N'Thomas'),
  (N'Ruby'),
  (N'Aiden'),
  (N'Mia');


INSERT INTO #ApellidoEN(valor) VALUES
  (N'Smith'),
  (N'Johnson'),
  (N'Brown'),
  (N'Williams'),
  (N'Jones'),
  (N'Miller'),
  (N'Davis'),
  (N'Wilson'),
  (N'Taylor'),
  (N'Anderson'),
  (N'Thomas'),
  (N'Moore'),
  (N'Martin'),
  (N'Jackson'),
  (N'Thompson'),
  (N'White'),
  (N'Harris'),
  (N'Clark'),
  (N'Lewis'),
  (N'Walker'),
  (N'Robinson'),
  (N'Hall'),
  (N'Young'),
  (N'Allen'),
  (N'King');


CREATE TABLE #Persona (
 numero INT NOT NULL PRIMARY KEY,
 dni CHAR(8) NOT NULL UNIQUE,
 nombres NVARCHAR(110) NOT NULL,
 apellidos NVARCHAR(120) NOT NULL,
 nacimiento DATE NOT NULL,
 origen_nombre VARCHAR(10) NOT NULL
);
INSERT INTO #Persona(numero,dni,nombres,apellidos,nacimiento,origen_nombre)
SELECT n.n,
       CONVERT(CHAR(8),10000000 + ((CONVERT(BIGINT,n.n)*4839157+29184001)%90000000)),
       CASE WHEN n.n%10=0
           THEN CONCAT(en1.valor,N' ',en2.valor)
           ELSE CONCAT(es1.valor,N' ',es2.valor) END,
       CASE WHEN n.n%10=0
           THEN CONCAT(en3.valor,N' ',en4.valor)
           ELSE CONCAT(es3.valor,N' ',es4.valor) END,
       DATEADD(day,(n.n*73 + (n.n*n.n)%511) % 17950,CONVERT(DATE,'19550101')),
       CASE WHEN n.n%10=0 THEN 'EN' ELSE 'ES' END
FROM #Numero n
CROSS APPLY (
   SELECT CONVERT(INT,((CONVERT(BIGINT,n.n)*131071 + 23789)%7562500)) AS xes,
          CONVERT(INT,((CONVERT(BIGINT,n.n)*1013 + 29)%360000)) AS xen
) x
JOIN #NombreES es1 ON es1.id=1 + x.xes%50
JOIN #NombreES es2 ON es2.id=1 + (x.xes/50)%50
JOIN #ApellidoES es3 ON es3.id=1 + (x.xes/2500)%55
JOIN #ApellidoES es4 ON es4.id=1 + (x.xes/137500)%55
JOIN #NombreEN en1 ON en1.id=1 + x.xen%24
JOIN #NombreEN en2 ON en2.id=1 + (x.xen/24)%24
JOIN #ApellidoEN en3 ON en3.id=1 + (x.xen/576)%25
JOIN #ApellidoEN en4 ON en4.id=1 + (x.xen/14400)%25
WHERE n.n BETWEEN 1 AND 6770;

INSERT INTO dbo.Cliente
(id_cliente,dni,nombres,apellidos,fecha_nacimiento,origen_nombre,celular_ficticio,email_ficticio,fecha_registro)
SELECT p.numero,p.dni,p.nombres,p.apellidos,p.nacimiento,p.origen_nombre,
       CONVERT(CHAR(9),900000000 + ((CONVERT(BIGINT,p.numero)*48619+183697)%100000000)),
        CONCAT('plazavea.demo.cliente.',p.numero,'@gmail.com'),
       DATEADD(day,(p.numero*37)%600,CONVERT(DATE,'20230101'))
FROM #Persona p WHERE p.numero BETWEEN 1 AND 6500;

INSERT INTO dbo.Empleado
(id_empleado,id_sucursal,dni,nombres,apellidos,fecha_nacimiento,origen_nombre,cargo,sueldo_mensual,fecha_ingreso)
SELECT p.numero-6500, 1+((p.numero-6501)/15),p.dni,p.nombres,p.apellidos,
       p.nacimiento,p.origen_nombre,
       CASE (p.numero-6501)%15
         WHEN 0 THEN N'Administrador de tienda'
         WHEN 1 THEN N'Jefe de operaciones'
         WHEN 2 THEN N'Encargado de almacén'
         WHEN 3 THEN N'Supervisor de cajas'
         WHEN 4 THEN N'Encargado de perecibles'
         WHEN 5 THEN N'Asistente de inventario'
         WHEN 6 THEN N'Asesor de atención'
         ELSE N'Cajero(a)' END,
       CONVERT(DECIMAL(10,2),CASE (p.numero-6501)%15
           WHEN 0 THEN 4300 WHEN 1 THEN 3100 WHEN 2 THEN 2700
           WHEN 3 THEN 2500 WHEN 4 THEN 2350 WHEN 5 THEN 1980
           ELSE 1550 + ((p.numero*13)%450) END),
       DATEADD(day,((p.numero*13)%610),CONVERT(DATE,'20240101'))
FROM #Persona p WHERE p.numero BETWEEN 6501 AND 6770;


/* FACTORES MENSUALES: AQUÍ SE PROGRAMAN LAS PROBLEMÁTICAS Y SUS CAUSAS.
   Callao abril-agosto 2026 -> retrasos de proveedor + faltantes de inventario.
   SJL abril-septiembre 2026 -> precio menos competitivo + demanda sensible.
   Piura julio 2025-octubre 2026 -> precio poco competitivo + escasas promos.
   Chiclayo julio 2026 -> campaña adicional y mejor conversión.
   No se adjudican estas cifras a plazaVea real; son supuestos experimentales. */
DECLARE @InicioMes DATE = '20250101', @FinMes DATE = '20261001';
INSERT INTO dbo.ContextoSucursalMes
(id_sucursal,mes,indice_precio,quiebre_stock_pct,demora_proveedor_dias,
 promociones_pct,indice_competencia,tasa_conversion_esperada)
SELECT s.id_sucursal, f.mes, q.indice_precio, q.quiebre_stock_pct,
       q.demora_proveedor_dias, q.promociones_pct, q.indice_competencia,
       CONVERT(DECIMAL(5,3), ROUND(CASE
            WHEN a.conv<0.080 THEN 0.080
            WHEN a.conv>0.550 THEN 0.550 ELSE a.conv END,3))
FROM dbo.Sucursal s CROSS JOIN #Numero n
CROSS APPLY (SELECT DATEADD(month,n.n,@InicioMes) AS mes) f
CROSS APPLY (SELECT
  (CHECKSUM(CONCAT('PM|',s.id_sucursal,'|',n.n)) & 2147483647)%11 AS rp,
  (CHECKSUM(CONCAT('ST|',s.id_sucursal,'|',n.n)) & 2147483647)%13 AS rs,
  (CHECKSUM(CONCAT('PR|',s.id_sucursal,'|',n.n)) & 2147483647)%7 AS rpro,
  (CHECKSUM(CONCAT('CO|',s.id_sucursal,'|',n.n)) & 2147483647)%7 AS rc
) r
CROSS APPLY (SELECT
  CONVERT(DECIMAL(6,3),ROUND(s.factor_precio_base + (r.rp-5)/1000.0
     + CASE WHEN s.id_sucursal=5 AND f.mes BETWEEN '20260401' AND '20260901' THEN 0.090
            WHEN s.id_sucursal=15 AND f.mes BETWEEN '20250701' AND '20261001' THEN 0.075
            ELSE 0 END,3)) AS indice_precio,
  CONVERT(DECIMAL(5,3),ROUND(s.quiebre_base + (r.rs-6)/1000.0
     + CASE WHEN s.id_sucursal=9 AND f.mes BETWEEN '20260401' AND '20260801' THEN 0.150
            ELSE 0 END,3)) AS quiebre_stock_pct,
  CONVERT(INT,s.demora_base_dias
     + CASE WHEN s.id_sucursal=9 AND f.mes BETWEEN '20260401' AND '20260801' THEN 8 ELSE 0 END
     + (r.rs%3)) AS demora_proveedor_dias,
  CONVERT(DECIMAL(5,2),s.promo_base_pct + r.rpro-3
     + CASE WHEN s.id_sucursal=13 AND f.mes='20260701' THEN 18
            WHEN s.id_sucursal=15 AND f.mes BETWEEN '20250701' AND '20261001' THEN -6
            ELSE 0 END) AS promociones_pct,
  CONVERT(DECIMAL(5,2),s.competencia_base + (r.rc-3)/100.0
     + CASE WHEN s.id_sucursal=5 AND f.mes BETWEEN '20260401' AND '20260901' THEN 0.07 ELSE 0 END) AS indice_competencia
) q
CROSS APPLY (SELECT
  s.conversion_base
   -0.58*q.quiebre_stock_pct
   -0.53*(CASE WHEN q.indice_precio>1 THEN q.indice_precio-1 ELSE 0 END)
   -0.065*(CASE WHEN q.indice_competencia>1 THEN q.indice_competencia-1 ELSE 0 END)
   +0.08*q.promociones_pct/100.0 AS conv
) a
WHERE n.n BETWEEN 0 AND DATEDIFF(month,@InicioMes,@FinMes);

INSERT INTO dbo.HipotesisNegocio
(id_hipotesis,id_sucursal,desde,hasta,problema_simulado,variable_disparadora,efecto_esperado,accion_propuesta)
VALUES
(1,5,'20260401','20260930',
 N'Baja conversión pese a alto tráfico de visitantes en SJL',
 N'Incremento del índice de precio y presión competitiva local',
 N'Menor proporción de visitantes con compra y ventas debajo de su potencial',
 N'Comparar precios por categoría y ensayar descuentos en canasta básica'),
(2,9,'20260401','20260831',
 N'Pérdida de ventas por desabastecimiento en Callao',
 N'Mayor quiebre de stock y retraso de entregas de proveedores',
 N'Caída de tickets, conversión y unidades en categorías afectadas',
 N'Mejorar reabastecimiento, stock de seguridad y entregas a tiempo'),
(3,15,'20250701','20261031',
 N'Rendimiento bajo por precios y pocas campañas en Piura',
 N'Aumento de precio respecto de referencia y reducción de promociones',
 N'Ticket unitario más alto, pero menos transacciones y menor conversión',
 N'Revisar elasticidad y campaña focalizada en productos esenciales'),
(4,13,'20260701','20260731',
 N'Campaña de promoción local en Chiclayo',
 N'Mayor proporción de líneas con descuento durante julio de 2026',
 N'Más conversiones e incremento de la venta durante la campaña',
 N'Medir margen incremental y repetir solo promociones rentables'),
(5,8,'20250101','20261031',
 N'Compra de canasta sensible al precio en Villa El Salvador',
 N'Precios relativos, competencia y poco alcance de promociones',
 N'Demanda concentrada en categorías económicas con conversión moderada',
 N'Evaluar surtido local, paquetes de ahorro y disponibilidad');

/* TABLA DE DÍAS: cada fila es sucursal x fecha; cambia entre fines de
   semana, quincenas, navidad, competencia y los factores del mes. */
CREATE TABLE #PlanDiario (
  id_sucursal INT NOT NULL, fecha DATE NOT NULL,
  visitantes INT NOT NULL, cantidad_ventas INT NOT NULL,
  CONSTRAINT PK_PlanDiario PRIMARY KEY(id_sucursal,fecha));
DECLARE @Inicio DATE='20250101', @Fin DATE='20261031';
INSERT INTO #PlanDiario(id_sucursal,fecha,visitantes,cantidad_ventas)
SELECT s.id_sucursal, f.fecha, v.visitantes,
       CASE WHEN vc.valor<1 THEN 1 WHEN vc.valor>v.visitantes THEN v.visitantes ELSE vc.valor END
FROM dbo.Sucursal s
CROSS JOIN #Numero n
CROSS APPLY(SELECT DATEADD(day,n.n,@Inicio) AS fecha) f
JOIN dbo.ContextoSucursalMes cm
  ON cm.id_sucursal=s.id_sucursal AND cm.mes=DATEFROMPARTS(YEAR(f.fecha),MONTH(f.fecha),1)
CROSS APPLY(SELECT
   (CHECKSUM(CONCAT('VD|',s.id_sucursal,'|',n.n)) & 2147483647)%53 AS rv,
   (CHECKSUM(CONCAT('CV|',s.id_sucursal,'|',n.n)) & 2147483647)%21 AS rc
) r
CROSS APPLY(SELECT CONVERT(INT,ROUND(s.trafico_base_diario
    * (0.73 + r.rv/100.0)
    * CASE WHEN DATEPART(weekday,f.fecha) IN (6,7) THEN 1.24 ELSE 1.00 END
    * CASE WHEN DAY(f.fecha) IN (15,30) THEN 1.14 ELSE 1.00 END
    * CASE WHEN MONTH(f.fecha)=12 THEN 1.27 ELSE 1.00 END,0)) AS visitantes) v
CROSS APPLY(SELECT CONVERT(INT,ROUND(v.visitantes
    * (cm.tasa_conversion_esperada + (r.rc-10)/1000.0),0)) AS valor) vc
WHERE n.n BETWEEN 0 AND DATEDIFF(day,@Inicio,@Fin);

INSERT INTO dbo.TraficoDiario(id_sucursal,fecha,visitantes,cantidad_ventas)
SELECT id_sucursal,fecha,visitantes,cantidad_ventas FROM #PlanDiario;

/* VENTA: una por cada conversión del plan, con ID consecutivo.
   Cliente, horario, personal, canal y pago son variados; el cajero
   SIEMPRE pertenece a la sucursal donde ocurrió la transacción. */
INSERT INTO dbo.Venta
(id_venta,fecha_hora,id_sucursal,id_cliente,id_empleado,id_metodo_pago,id_canal,total_venta)
SELECT CONVERT(BIGINT,ROW_NUMBER() OVER(ORDER BY p.fecha,p.id_sucursal,n.n)),
       DATEADD(minute,480+(r.rhora%840),CONVERT(DATETIME2(0),p.fecha)),
       p.id_sucursal,1+(r.rcliente%6500),
       (p.id_sucursal-1)*15 + 1+(r.rempleado%15),
       CASE WHEN (r.rpago%100)<24 THEN 1 ELSE 2 END,
       CASE WHEN (r.rcanal%100)<80 THEN 1
            WHEN (r.rcanal%100)<90 THEN 2 ELSE 3 END,
       CONVERT(DECIMAL(16,2),0)
FROM #PlanDiario p
JOIN #Numero n ON n.n BETWEEN 1 AND p.cantidad_ventas
CROSS APPLY (SELECT
   (CHECKSUM(CONCAT('CL|',p.id_sucursal,'|',CONVERT(CHAR(8),p.fecha,112),'|',n.n)) & 2147483647) AS rcliente,
   (CHECKSUM(CONCAT('EM|',p.id_sucursal,'|',CONVERT(CHAR(8),p.fecha,112),'|',n.n)) & 2147483647) AS rempleado,
   (CHECKSUM(CONCAT('HO|',p.id_sucursal,'|',CONVERT(CHAR(8),p.fecha,112),'|',n.n)) & 2147483647) AS rhora,
   (CHECKSUM(CONCAT('PA|',p.id_sucursal,'|',CONVERT(CHAR(8),p.fecha,112),'|',n.n)) & 2147483647) AS rpago,
   (CHECKSUM(CONCAT('CA|',p.id_sucursal,'|',CONVERT(CHAR(8),p.fecha,112),'|',n.n)) & 2147483647) AS rcanal
) r;

/* DETALLE: 1 a 4 líneas por venta, producto según afinidad regional.
   24% de categorías favoritas 1; 18% favoritas 2; resto disperso.
   El descuento se aplica a precios realmente registrados y se mantiene
   la identidad aritmética de subtotales, costos y margen por línea. */
INSERT INTO dbo.DetalleVenta
(id_venta,linea,id_producto,cantidad,precio_lista_unitario,descuento_pct,
 precio_neto_unitario,costo_unitario,subtotal_bruto,importe_descuento,
 total_linea,costo_linea,margen_linea)
SELECT v.id_venta,l.linea,p.id_producto,q.cantidad,px.precio_lista,d.descuento,
       pn.precio_neto,p.costo_unitario,
       CONVERT(DECIMAL(16,2),q.cantidad*px.precio_lista),
       CONVERT(DECIMAL(16,2),q.cantidad*(px.precio_lista-pn.precio_neto)),
       CONVERT(DECIMAL(16,2),q.cantidad*pn.precio_neto),
       CONVERT(DECIMAL(16,2),q.cantidad*p.costo_unitario),
       CONVERT(DECIMAL(16,2),q.cantidad*(pn.precio_neto-p.costo_unitario))
FROM dbo.Venta v
JOIN dbo.Sucursal s ON s.id_sucursal=v.id_sucursal
JOIN dbo.ContextoSucursalMes cm ON cm.id_sucursal=v.id_sucursal
 AND cm.mes=DATEFROMPARTS(YEAR(v.fecha_hora),MONTH(v.fecha_hora),1)
CROSS JOIN (VALUES(1),(2),(3),(4)) l(linea)
CROSS APPLY (SELECT
   (CHECKSUM(CONCAT('LN|',v.id_venta)) & 2147483647)%4 AS rlineas,
   (CHECKSUM(CONCAT('CT|',v.id_venta,'|',l.linea)) & 2147483647)%100 AS rcat,
   (CHECKSUM(CONCAT('OT|',v.id_venta,'|',l.linea)) & 2147483647)%20 AS rotra,
   (CHECKSUM(CONCAT('PD|',v.id_venta,'|',l.linea)) & 2147483647)%65 AS rprod,
   (CHECKSUM(CONCAT('Q1|',v.id_venta,'|',l.linea)) & 2147483647)%100 AS rqty,
   (CHECKSUM(CONCAT('Q2|',v.id_venta,'|',l.linea)) & 2147483647)%7 AS rqty2,
   (CHECKSUM(CONCAT('DS|',v.id_venta,'|',l.linea)) & 2147483647)%100 AS rpromo,
   (CHECKSUM(CONCAT('D2|',v.id_venta,'|',l.linea)) & 2147483647)%5 AS rdescuento
) r
CROSS APPLY(SELECT CASE WHEN r.rcat<24 THEN s.categoria_preferida_1
                        WHEN r.rcat<42 THEN s.categoria_preferida_2
                        ELSE 1+r.rotra END AS id_categoria) cat
JOIN dbo.Producto p ON p.id_producto=(cat.id_categoria-1)*65 + 1+r.rprod
CROSS APPLY(SELECT CASE WHEN r.rqty>=97 THEN 5+r.rqty2
                        ELSE 1+(r.rqty%3) END AS cantidad) q
CROSS APPLY(SELECT CONVERT(DECIMAL(12,2),ROUND(p.precio_referencia*cm.indice_precio,2)) AS precio_lista) px
CROSS APPLY(SELECT CONVERT(DECIMAL(4,2),CASE
   WHEN r.rpromo<cm.promociones_pct THEN 0.05*(1+r.rdescuento)
   ELSE 0 END) AS descuento) d
CROSS APPLY(SELECT CONVERT(DECIMAL(12,2),ROUND(px.precio_lista*(1-d.descuento),2)) AS precio_neto) pn
WHERE l.linea <= 1+r.rlineas;

/* El total de cabecera procede exclusivamente de detalles efectivamente vendidos. */
UPDATE v SET v.total_venta=x.total
FROM dbo.Venta v
JOIN (
    SELECT id_venta,CONVERT(DECIMAL(16,2),SUM(total_linea)) AS total
    FROM dbo.DetalleVenta GROUP BY id_venta
) x ON x.id_venta=v.id_venta;

/* Entregas por sucursal/categoría/mes; el resultado depende del quiebre
   y demora registrados arriba. */
INSERT INTO dbo.AbastecimientoMes
(id_sucursal,mes,id_categoria,pedidos_generados,pedidos_atrasados,unidades_no_entregadas)
SELECT cm.id_sucursal,cm.mes,c.id_categoria,p.pedidos,
       CONVERT(INT,ROUND(p.pedidos*a.pct_atrasos,0)),
       CONVERT(INT,ROUND((cm.quiebre_stock_pct*100.0 + r.rstock%9)
                          *(2+r.rstock%4),0))
FROM dbo.ContextoSucursalMes cm CROSS JOIN dbo.Categoria c
CROSS APPLY(SELECT
  (CHECKSUM(CONCAT('PED|',cm.id_sucursal,'|',CONVERT(CHAR(8),cm.mes,112),'|',c.id_categoria)) & 2147483647)%13 AS rped,
  (CHECKSUM(CONCAT('RAT|',cm.id_sucursal,'|',CONVERT(CHAR(8),cm.mes,112),'|',c.id_categoria)) & 2147483647)%11 AS rtardio,
  (CHECKSUM(CONCAT('FAL|',cm.id_sucursal,'|',CONVERT(CHAR(8),cm.mes,112),'|',c.id_categoria)) & 2147483647)%15 AS rstock
) r
CROSS APPLY(SELECT 5+r.rped AS pedidos) p
CROSS APPLY(SELECT CASE WHEN z.pct>0.95 THEN 0.95 ELSE z.pct END AS pct_atrasos
 FROM (SELECT cm.quiebre_stock_pct*0.80 + cm.demora_proveedor_dias*0.025
              + r.rtardio/100.0 AS pct) z) a;

/* Stock al cierre del período: es una fotografía, NO un inventario histórico.
   En sucursales con mayor quiebre hay más SKUs agotados. */
INSERT INTO dbo.InventarioActual(id_sucursal,id_producto,fecha_corte,stock_actual,stock_minimo)
SELECT s.id_sucursal,p.id_producto,'20261031',
       CASE WHEN r.ragotado%100 < cm.quiebre_stock_pct*100 THEN 0
            ELSE 1+(r.rcantidad%91) END,
       7+(r.rminimo%24)
FROM dbo.Sucursal s CROSS JOIN dbo.Producto p
JOIN dbo.ContextoSucursalMes cm ON cm.id_sucursal=s.id_sucursal AND cm.mes='20261001'
CROSS APPLY (SELECT
   (CHECKSUM(CONCAT('AG|',s.id_sucursal,'|',p.id_producto)) & 2147483647) AS ragotado,
   (CHECKSUM(CONCAT('CA|',s.id_sucursal,'|',p.id_producto)) & 2147483647) AS rcantidad,
   (CHECKSUM(CONCAT('MI|',s.id_sucursal,'|',p.id_producto)) & 2147483647) AS rminimo
) r;


        END;
        EXEC sys.sp_addextendedproperty @name=N'PlazaVeaCargaInicial', @value=1;
    END
    ELSE
        PRINT N'Carga inicial ya registrada. Se conservaron los datos existentes.';

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
EXEC dbo.usp_CargarDatosInicialesPlazaVea;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Venta') AND name=N'IX_Venta_FechaSucursal')
CREATE INDEX IX_Venta_FechaSucursal ON dbo.Venta(fecha_hora,id_sucursal)
 INCLUDE(total_venta,id_cliente,id_metodo_pago,id_canal);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Venta') AND name=N'IX_Venta_SucursalFecha')
CREATE INDEX IX_Venta_SucursalFecha ON dbo.Venta(id_sucursal,fecha_hora)
 INCLUDE(total_venta);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.DetalleVenta') AND name=N'IX_Detalle_Producto')
CREATE INDEX IX_Detalle_Producto ON dbo.DetalleVenta(id_producto)
 INCLUDE(id_venta,cantidad,total_linea,margen_linea);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Producto') AND name=N'IX_Producto_Categoria')
CREATE INDEX IX_Producto_Categoria ON dbo.Producto(id_categoria);
GO

-- 4. Crear el modelo estrella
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

   En Power BI importar las tablas dw.* con el asistente de SQL Server.
   No cruzar hechos entre sí directamente, solo a través de dimensiones.
   ============================================================= */
IF OBJECT_ID(N'dw.DimFecha', N'U') IS NULL
CREATE TABLE dw.DimFecha (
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
IF OBJECT_ID(N'dw.DimSucursal', N'U') IS NULL
CREATE TABLE dw.DimSucursal (
  id_sucursal INT NOT NULL CONSTRAINT PK_DimSucursal PRIMARY KEY,
  sucursal NVARCHAR(110) NOT NULL,
  distrito NVARCHAR(70) NOT NULL,
  provincia NVARCHAR(70) NOT NULL,
  departamento NVARCHAR(70) NOT NULL,
  perfil_zona NVARCHAR(65) NOT NULL,
  categoria_favorita_1 NVARCHAR(80) NOT NULL,
  categoria_favorita_2 NVARCHAR(80) NOT NULL
);
IF OBJECT_ID(N'dw.DimProducto', N'U') IS NULL
CREATE TABLE dw.DimProducto (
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
IF OBJECT_ID(N'dw.DimCliente', N'U') IS NULL
CREATE TABLE dw.DimCliente (
  id_cliente INT NOT NULL CONSTRAINT PK_DimCliente PRIMARY KEY,
  dni_ficticio CHAR(8) NOT NULL,
  nombres NVARCHAR(110) NOT NULL,
  apellidos NVARCHAR(120) NOT NULL,
  fecha_nacimiento DATE NOT NULL,
  origen_nombre VARCHAR(10) NOT NULL,
  fecha_registro DATE NOT NULL
);
IF OBJECT_ID(N'dw.DimEmpleado', N'U') IS NULL
CREATE TABLE dw.DimEmpleado (
  id_empleado INT NOT NULL CONSTRAINT PK_DimEmpleado PRIMARY KEY,
  dni_ficticio CHAR(8) NOT NULL,
  nombres NVARCHAR(110) NOT NULL,
  apellidos NVARCHAR(120) NOT NULL,
  fecha_nacimiento DATE NOT NULL,
  cargo NVARCHAR(45) NOT NULL,
  fecha_ingreso DATE NOT NULL
);
IF OBJECT_ID(N'dw.DimMetodoPago', N'U') IS NULL
CREATE TABLE dw.DimMetodoPago (
  id_metodo_pago INT NOT NULL CONSTRAINT PK_DimMetodoPago PRIMARY KEY,
  metodo NVARCHAR(35) NOT NULL
);
IF OBJECT_ID(N'dw.DimCanal', N'U') IS NULL
CREATE TABLE dw.DimCanal (
  id_canal INT NOT NULL CONSTRAINT PK_DimCanal PRIMARY KEY,
  canal NVARCHAR(35) NOT NULL
);
IF OBJECT_ID(N'dw.FactVentas', N'U') IS NULL
CREATE TABLE dw.FactVentas (
  id_detalle BIGINT NOT NULL CONSTRAINT PK_FactVentas PRIMARY KEY,
  id_venta BIGINT NOT NULL,
  id_fecha INT NOT NULL CONSTRAINT FK_FactVentas_Fecha REFERENCES dw.DimFecha(id_fecha),
  id_sucursal INT NOT NULL CONSTRAINT FK_FactVentas_Sucursal REFERENCES dw.DimSucursal(id_sucursal),
  id_producto INT NOT NULL CONSTRAINT FK_FactVentas_Producto REFERENCES dw.DimProducto(id_producto),
  id_cliente INT NOT NULL CONSTRAINT FK_FactVentas_Cliente REFERENCES dw.DimCliente(id_cliente),
  id_empleado INT NOT NULL CONSTRAINT FK_FactVentas_Empleado REFERENCES dw.DimEmpleado(id_empleado),
  id_metodo_pago INT NOT NULL CONSTRAINT FK_FactVentas_Pago REFERENCES dw.DimMetodoPago(id_metodo_pago),
  id_canal INT NOT NULL CONSTRAINT FK_FactVentas_Canal REFERENCES dw.DimCanal(id_canal),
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
IF OBJECT_ID(N'dw.FactTraficoDiario', N'U') IS NULL
CREATE TABLE dw.FactTraficoDiario (
  id_fecha INT NOT NULL REFERENCES dw.DimFecha(id_fecha),
  id_sucursal INT NOT NULL REFERENCES dw.DimSucursal(id_sucursal),
  visitantes INT NOT NULL,
  compras INT NOT NULL,
  CONSTRAINT PK_FactTraficoDiario PRIMARY KEY(id_fecha,id_sucursal)
);
IF OBJECT_ID(N'dw.FactContextoMensual', N'U') IS NULL
CREATE TABLE dw.FactContextoMensual (
  id_fecha INT NOT NULL REFERENCES dw.DimFecha(id_fecha),
  id_sucursal INT NOT NULL REFERENCES dw.DimSucursal(id_sucursal),
  indice_precio DECIMAL(6,3) NOT NULL,
  quiebre_stock_pct DECIMAL(5,3) NOT NULL,
  demora_proveedor_dias INT NOT NULL,
  promociones_pct DECIMAL(5,2) NOT NULL,
  indice_competencia DECIMAL(5,2) NOT NULL,
  tasa_conversion_esperada DECIMAL(5,3) NOT NULL,
  CONSTRAINT PK_FactContextoMensual PRIMARY KEY(id_fecha,id_sucursal)
);
IF OBJECT_ID(N'dw.FactInventarioActual', N'U') IS NULL
CREATE TABLE dw.FactInventarioActual (
  id_fecha INT NOT NULL REFERENCES dw.DimFecha(id_fecha),
  id_sucursal INT NOT NULL REFERENCES dw.DimSucursal(id_sucursal),
  id_producto INT NOT NULL REFERENCES dw.DimProducto(id_producto),
  stock_actual INT NOT NULL,
  stock_minimo INT NOT NULL,
  CONSTRAINT PK_FactInventarioActual PRIMARY KEY(id_sucursal,id_producto)
);
GO

-- 5. Cargar y actualizar el modelo estrella
CREATE OR ALTER PROCEDURE dw.usp_ActualizarDatamart
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET DATEFIRST 1;
    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @bloqueo int;
        EXEC @bloqueo = sys.sp_getapplock @Resource=N'PlazaVea_ETL',
            @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=60000;
        IF @bloqueo < 0
            THROW 51302, N'Hay otra carga en curso. Vuelve a intentarlo.', 1;

-- Se reemplazan los datos derivados de dw dentro de la misma transacción.
-- Se borran los hechos antes de las dimensiones para respetar las relaciones.
DELETE FROM dw.FactVentas;
DELETE FROM dw.FactTraficoDiario;
DELETE FROM dw.FactContextoMensual;
DELETE FROM dw.FactInventarioActual;
DELETE FROM dw.DimFecha;
DELETE FROM dw.DimSucursal;
DELETE FROM dw.DimProducto;
DELETE FROM dw.DimCliente;
DELETE FROM dw.DimEmpleado;
DELETE FROM dw.DimMetodoPago;
DELETE FROM dw.DimCanal;

/* DIMENSIONES 100% calcadas de sus registros originales: jamás se
   vuelve a sortear la edad, DNI, producto, tienda o personal. */
INSERT INTO dw.DimFecha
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
    UNION SELECT CONVERT(date,fecha_hora) FROM dbo.Venta
    UNION SELECT fecha FROM dbo.TraficoDiario
    UNION SELECT mes FROM dbo.ContextoSucursalMes
    UNION SELECT fecha_corte FROM dbo.InventarioActual
) f;

INSERT INTO dw.DimSucursal
(id_sucursal,sucursal,distrito,provincia,departamento,perfil_zona,categoria_favorita_1,categoria_favorita_2)
SELECT s.id_sucursal,s.nombre,s.distrito,s.provincia,s.departamento,s.perfil_zona,
       c1.nombre,c2.nombre
FROM dbo.Sucursal s
JOIN dbo.Categoria c1 ON c1.id_categoria=s.categoria_preferida_1
JOIN dbo.Categoria c2 ON c2.id_categoria=s.categoria_preferida_2;

INSERT INTO dw.DimProducto
(id_producto,sku,producto,marca,categoria,seccion,presentacion,proveedor,precio_referencia,costo_referencia)
SELECT p.id_producto,p.sku,p.descripcion,p.marca,c.nombre,c.seccion,p.presentacion,
       pr.razon_social,p.precio_referencia,p.costo_unitario
FROM dbo.Producto p
JOIN dbo.Categoria c ON c.id_categoria=p.id_categoria
JOIN dbo.Proveedor pr ON pr.id_proveedor=p.id_proveedor;

INSERT INTO dw.DimCliente
(id_cliente,dni_ficticio,nombres,apellidos,fecha_nacimiento,origen_nombre,fecha_registro)
SELECT id_cliente,dni,nombres,apellidos,fecha_nacimiento,origen_nombre,fecha_registro
FROM dbo.Cliente;
INSERT INTO dw.DimEmpleado
(id_empleado,dni_ficticio,nombres,apellidos,fecha_nacimiento,cargo,fecha_ingreso)
SELECT id_empleado,dni,nombres,apellidos,fecha_nacimiento,cargo,fecha_ingreso FROM dbo.Empleado;
INSERT INTO dw.DimMetodoPago(id_metodo_pago,metodo)
SELECT id_metodo_pago,metodo FROM dbo.MetodoPago;
INSERT INTO dw.DimCanal(id_canal,canal)
SELECT id_canal,canal FROM dbo.CanalVenta;

/* Inserción hechos después de todas las dimensiones: FK quedan ACTIVAS. */
INSERT INTO dw.FactVentas
(id_detalle,id_venta,id_fecha,id_sucursal,id_producto,id_cliente,id_empleado,
 id_metodo_pago,id_canal,cantidad,precio_lista_unitario,precio_neto_unitario,
 descuento_pct,venta_bruta,descuento_total,venta_neta,costo_total,margen_bruto)
SELECT d.id_detalle,v.id_venta,
       YEAR(v.fecha_hora)*10000 + MONTH(v.fecha_hora)*100 + DAY(v.fecha_hora),
       v.id_sucursal,d.id_producto,v.id_cliente,v.id_empleado,v.id_metodo_pago,v.id_canal,
       d.cantidad,d.precio_lista_unitario,d.precio_neto_unitario,d.descuento_pct,
       d.subtotal_bruto,d.importe_descuento,d.total_linea,d.costo_linea,d.margen_linea
FROM dbo.DetalleVenta d JOIN dbo.Venta v ON v.id_venta=d.id_venta;

INSERT INTO dw.FactTraficoDiario(id_fecha,id_sucursal,visitantes,compras)
SELECT YEAR(fecha)*10000+MONTH(fecha)*100+DAY(fecha),id_sucursal,visitantes,cantidad_ventas
FROM dbo.TraficoDiario;

INSERT INTO dw.FactContextoMensual
(id_fecha,id_sucursal,indice_precio,quiebre_stock_pct,demora_proveedor_dias,
 promociones_pct,indice_competencia,tasa_conversion_esperada)
SELECT YEAR(mes)*10000+MONTH(mes)*100+DAY(mes),id_sucursal,indice_precio,
       quiebre_stock_pct,demora_proveedor_dias,promociones_pct,indice_competencia,
       tasa_conversion_esperada
FROM dbo.ContextoSucursalMes;

INSERT INTO dw.FactInventarioActual
(id_fecha,id_sucursal,id_producto,stock_actual,stock_minimo)
SELECT YEAR(fecha_corte)*10000+MONTH(fecha_corte)*100+DAY(fecha_corte),
       id_sucursal,id_producto,stock_actual,stock_minimo
FROM dbo.InventarioActual;



IF (SELECT COUNT_BIG(*) FROM dw.FactVentas) <> (SELECT COUNT_BIG(*) FROM dbo.DetalleVenta)
    THROW 51010, N'El número de líneas del datamart difiere del origen.', 1;

IF (SELECT COUNT_BIG(*) FROM dw.FactTraficoDiario) <> (SELECT COUNT_BIG(*) FROM dbo.TraficoDiario)
   OR (SELECT COUNT_BIG(*) FROM dw.FactContextoMensual) <> (SELECT COUNT_BIG(*) FROM dbo.ContextoSucursalMes)
   OR (SELECT COUNT_BIG(*) FROM dw.FactInventarioActual) <> (SELECT COUNT_BIG(*) FROM dbo.InventarioActual)
    THROW 51011, N'Los conteos de los hechos del datamart difieren del origen.', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    -- Resultados de la carga en la pestaña Resultados de SSMS.
    SELECT N'ETL completado' AS Estado, SYSDATETIME() AS FechaDeCarga;

    SELECT N'DimFecha' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.DimFecha
    UNION ALL
    SELECT N'DimSucursal' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.DimSucursal
    UNION ALL
    SELECT N'DimProducto' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.DimProducto
    UNION ALL
    SELECT N'DimCliente' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.DimCliente
    UNION ALL
    SELECT N'DimEmpleado' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.DimEmpleado
    UNION ALL
    SELECT N'DimMetodoPago' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.DimMetodoPago
    UNION ALL
    SELECT N'DimCanal' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.DimCanal
    UNION ALL
    SELECT N'FactVentas' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.FactVentas
    UNION ALL
    SELECT N'FactTraficoDiario' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.FactTraficoDiario
    UNION ALL
    SELECT N'FactContextoMensual' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.FactContextoMensual
    UNION ALL
    SELECT N'FactInventarioActual' AS Tabla, COUNT_BIG(*) AS Filas FROM dw.FactInventarioActual;

    -- Indicadores calculados sobre todas las ventas cargadas.
    SELECT COUNT_BIG(*) AS LineasDeVenta,
           COUNT_BIG(DISTINCT id_venta) AS Tickets,
           COALESCE(SUM(CONVERT(bigint,cantidad)),0) AS Unidades,
           COALESCE(SUM(venta_neta),0) AS VentasNetas,
           COALESCE(SUM(margen_bruto),0) AS MargenBruto
    FROM dw.FactVentas;

    -- Resumen de ventas por sucursal.
    SELECT s.sucursal AS Sucursal, COUNT_BIG(DISTINCT f.id_venta) AS Tickets,
           SUM(f.venta_neta) AS VentasNetas, SUM(f.margen_bruto) AS MargenBruto
    FROM dw.FactVentas f
    JOIN dw.DimSucursal s ON s.id_sucursal=f.id_sucursal
    GROUP BY s.id_sucursal, s.sucursal
    ORDER BY VentasNetas DESC, s.id_sucursal;

    SELECT TOP (10) N'DimFecha' AS Tabla, *
    FROM dw.DimFecha ORDER BY id_fecha;

    SELECT TOP (10) N'DimSucursal' AS Tabla, *
    FROM dw.DimSucursal ORDER BY id_sucursal;

    SELECT TOP (10) N'DimProducto' AS Tabla, *
    FROM dw.DimProducto ORDER BY id_producto;

    SELECT TOP (10) N'DimCliente' AS Tabla, id_cliente, origen_nombre, fecha_registro
    FROM dw.DimCliente ORDER BY id_cliente;

    SELECT TOP (10) N'DimEmpleado' AS Tabla, id_empleado, cargo, fecha_ingreso
    FROM dw.DimEmpleado ORDER BY id_empleado;

    SELECT TOP (10) N'DimMetodoPago' AS Tabla, *
    FROM dw.DimMetodoPago ORDER BY id_metodo_pago;

    SELECT TOP (10) N'DimCanal' AS Tabla, *
    FROM dw.DimCanal ORDER BY id_canal;

    SELECT TOP (10) N'FactVentas' AS Tabla, *
    FROM dw.FactVentas ORDER BY id_detalle DESC;

    SELECT TOP (10) N'FactTraficoDiario' AS Tabla, *
    FROM dw.FactTraficoDiario ORDER BY id_fecha DESC, id_sucursal;

    SELECT TOP (10) N'FactContextoMensual' AS Tabla, *
    FROM dw.FactContextoMensual ORDER BY id_fecha DESC, id_sucursal;

    SELECT TOP (10) N'FactInventarioActual' AS Tabla, *
    FROM dw.FactInventarioActual ORDER BY id_sucursal, id_producto;

END;
GO
EXEC dw.usp_ActualizarDatamart;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dw.FactVentas') AND name=N'IX_FactVentas_FechaSucursal')
CREATE INDEX IX_FactVentas_FechaSucursal ON dw.FactVentas(id_fecha,id_sucursal)
 INCLUDE(venta_neta,cantidad,margen_bruto,id_venta);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dw.FactVentas') AND name=N'IX_FactVentas_SucursalProducto')
CREATE INDEX IX_FactVentas_SucursalProducto ON dw.FactVentas(id_sucursal,id_producto)
 INCLUDE(venta_neta,cantidad,margen_bruto);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dw.FactVentas') AND name=N'IX_FactVentas_Cliente')
CREATE INDEX IX_FactVentas_Cliente ON dw.FactVentas(id_cliente);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dw.FactVentas') AND name=N'IX_FactVentas_Pago')
CREATE INDEX IX_FactVentas_Pago ON dw.FactVentas(id_metodo_pago);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dw.FactVentas') AND name=N'IX_FactVentas_Canal')
CREATE INDEX IX_FactVentas_Canal ON dw.FactVentas(id_canal);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dw.FactVentas') AND name=N'IX_FactVentas_Empleado')
CREATE INDEX IX_FactVentas_Empleado ON dw.FactVentas(id_empleado);
GO

-- 6. Crear las vistas para Power BI y Databricks
/* =============================================================
   VISTAS PARA DATABRICKS / POWER BI
   ============================================================= */
CREATE OR ALTER VIEW bi.vw_VentasDetalladas
AS
SELECT f.id_detalle,f.id_venta,d.fecha,d.anio,d.trimestre,d.mes,d.nombre_mes,d.anio_mes,
       s.id_sucursal,s.sucursal,s.distrito,s.provincia,s.departamento,s.perfil_zona,
       p.id_producto,p.sku,p.producto,p.categoria,p.seccion,p.marca,p.presentacion,
       c.id_cliente,c.dni_ficticio AS dni_cliente_ficticio,
       CONCAT(c.nombres,N' ',c.apellidos) AS cliente,
       c.fecha_nacimiento AS fecha_nacimiento_cliente,
       e.id_empleado,CONCAT(e.nombres,N' ',e.apellidos) AS empleado,e.cargo,
       mp.metodo AS metodo_pago,cv.canal,
       f.cantidad,f.precio_lista_unitario,f.precio_neto_unitario,f.descuento_pct,
       f.venta_bruta,f.descuento_total,f.venta_neta,f.costo_total,f.margen_bruto
FROM dw.FactVentas f
JOIN dw.DimFecha d ON d.id_fecha=f.id_fecha
JOIN dw.DimSucursal s ON s.id_sucursal=f.id_sucursal
JOIN dw.DimProducto p ON p.id_producto=f.id_producto
JOIN dw.DimCliente c ON c.id_cliente=f.id_cliente
JOIN dw.DimEmpleado e ON e.id_empleado=f.id_empleado
JOIN dw.DimMetodoPago mp ON mp.id_metodo_pago=f.id_metodo_pago
JOIN dw.DimCanal cv ON cv.id_canal=f.id_canal;
GO

CREATE OR ALTER VIEW bi.vw_DiagnosticoSucursalMes
AS
WITH Encabezados AS (
 SELECT id_sucursal,DATEFROMPARTS(YEAR(fecha_hora),MONTH(fecha_hora),1) AS mes,
        COUNT_BIG(*) AS transacciones,SUM(total_venta) AS ingresos
 FROM dbo.Venta
 GROUP BY id_sucursal,DATEFROMPARTS(YEAR(fecha_hora),MONTH(fecha_hora),1)
),
Lineas AS (
 SELECT v.id_sucursal,DATEFROMPARTS(YEAR(v.fecha_hora),MONTH(v.fecha_hora),1) AS mes,
        SUM(d.cantidad) AS unidades,
        SUM(d.subtotal_bruto) AS ventas_brutas,
        SUM(d.importe_descuento) AS descuentos,
        SUM(d.costo_linea) AS costos,
        SUM(d.margen_linea) AS margen_bruto,
        SUM(CASE WHEN d.descuento_pct>0 THEN 1 ELSE 0 END) AS lineas_promocion,
        COUNT_BIG(*) AS lineas_totales
 FROM dbo.Venta v JOIN dbo.DetalleVenta d ON d.id_venta=v.id_venta
 GROUP BY v.id_sucursal,DATEFROMPARTS(YEAR(v.fecha_hora),MONTH(v.fecha_hora),1)
),
Visitas AS (
 SELECT id_sucursal,DATEFROMPARTS(YEAR(fecha),MONTH(fecha),1) AS mes,
        SUM(visitantes) AS visitantes,SUM(cantidad_ventas) AS compras_registradas
 FROM dbo.TraficoDiario
 GROUP BY id_sucursal,DATEFROMPARTS(YEAR(fecha),MONTH(fecha),1)
)
SELECT cm.mes,YEAR(cm.mes) AS anio,MONTH(cm.mes) AS mes_numero,
       s.id_sucursal,s.nombre AS sucursal,s.distrito,s.provincia,s.departamento,
       s.perfil_zona,
        COALESCE(en.transacciones,0) AS transacciones,
        COALESCE(en.ingresos,0) AS ventas_netas,
        COALESCE(li.ventas_brutas,0) AS ventas_brutas,
        COALESCE(li.descuentos,0) AS descuentos,
        COALESCE(li.costos,0) AS costos,
        COALESCE(li.margen_bruto,0) AS margen_bruto,
        COALESCE(li.unidades,0) AS unidades,
        COALESCE(li.lineas_promocion,0) AS lineas_promocion,
        COALESCE(li.lineas_totales,0) AS lineas_totales,
       CONVERT(DECIMAL(12,2),en.ingresos/NULLIF(CONVERT(DECIMAL(18,2),en.transacciones),0)) AS ticket_promedio,
       CONVERT(DECIMAL(8,2),100.0*li.margen_bruto/NULLIF(en.ingresos,0)) AS margen_pct,
       vi.visitantes,
       CONVERT(DECIMAL(8,2),100.0*COALESCE(en.transacciones,0)/NULLIF(vi.visitantes,0)) AS conversion_real_pct,
       CONVERT(DECIMAL(8,2),100.0*li.lineas_promocion/NULLIF(li.lineas_totales,0)) AS pct_lineas_con_descuento,
       cm.indice_precio,cm.quiebre_stock_pct,cm.demora_proveedor_dias,
       cm.promociones_pct,cm.indice_competencia,cm.tasa_conversion_esperada,
CASE WHEN COALESCE(en.transacciones,0) < vi.visitantes*s.conversion_base
          THEN CONVERT(INT,ROUND(vi.visitantes*s.conversion_base-COALESCE(en.transacciones,0),0))
         ELSE 0 END AS brecha_compras_vs_conversion_base
FROM dbo.ContextoSucursalMes cm
JOIN dbo.Sucursal s ON s.id_sucursal=cm.id_sucursal
 LEFT JOIN Encabezados en ON en.id_sucursal=cm.id_sucursal AND en.mes=cm.mes
 LEFT JOIN Lineas li ON li.id_sucursal=cm.id_sucursal AND li.mes=cm.mes
 LEFT JOIN Visitas vi ON vi.id_sucursal=cm.id_sucursal AND vi.mes=cm.mes;
GO

CREATE OR ALTER VIEW bi.vw_TopProductosSucursal
AS
WITH Ranking AS (
 SELECT s.id_sucursal,s.nombre AS sucursal,p.id_producto,p.descripcion AS producto,
        c.nombre AS categoria,
        SUM(d.cantidad) AS unidades_vendidas,
        SUM(d.total_linea) AS ventas_netas,
        ROW_NUMBER() OVER (PARTITION BY s.id_sucursal
            ORDER BY SUM(d.cantidad) DESC,SUM(d.total_linea) DESC,p.id_producto) AS posicion
 FROM dbo.DetalleVenta d
 JOIN dbo.Venta v ON v.id_venta=d.id_venta
 JOIN dbo.Sucursal s ON s.id_sucursal=v.id_sucursal
 JOIN dbo.Producto p ON p.id_producto=d.id_producto
 JOIN dbo.Categoria c ON c.id_categoria=p.id_categoria
 GROUP BY s.id_sucursal,s.nombre,p.id_producto,p.descripcion,c.nombre
)
SELECT * FROM Ranking WHERE posicion<=10;
GO

CREATE OR ALTER VIEW bi.vw_Abastecimiento
AS
SELECT a.mes,s.id_sucursal,s.nombre AS sucursal,s.departamento,s.distrito,
       c.id_categoria,c.nombre AS categoria,a.pedidos_generados,a.pedidos_atrasados,
       a.unidades_no_entregadas,
       CONVERT(DECIMAL(8,2),100.0*a.pedidos_atrasados/NULLIF(a.pedidos_generados,0)) AS pct_pedidos_atrasados,
       cm.quiebre_stock_pct,cm.demora_proveedor_dias
FROM dbo.AbastecimientoMes a
JOIN dbo.Sucursal s ON s.id_sucursal=a.id_sucursal
JOIN dbo.Categoria c ON c.id_categoria=a.id_categoria
JOIN dbo.ContextoSucursalMes cm ON cm.id_sucursal=a.id_sucursal AND cm.mes=a.mes;
GO

CREATE OR ALTER VIEW bi.vw_HipotesisConIndicadores
AS
SELECT h.id_hipotesis,h.id_sucursal,d.sucursal,h.desde,h.hasta,
       h.problema_simulado,h.variable_disparadora,h.efecto_esperado,h.accion_propuesta,
       d.mes,d.ventas_netas,d.transacciones,d.visitantes,d.conversion_real_pct,
       d.indice_precio,d.quiebre_stock_pct,d.demora_proveedor_dias,
       d.promociones_pct,d.indice_competencia,d.margen_pct
FROM dbo.HipotesisNegocio h
JOIN bi.vw_DiagnosticoSucursalMes d ON d.id_sucursal=h.id_sucursal
 AND d.mes BETWEEN DATEFROMPARTS(YEAR(h.desde),MONTH(h.desde),1)
                AND DATEFROMPARTS(YEAR(h.hasta),MONTH(h.hasta),1);
GO

/* Edad calculada a UNA fecha de corte, jamás almacenada como valor variable.
   Sin DOB inventada para cada venta. La edad cambia solo si cambia la
   fecha de corte solicitada. */
CREATE OR ALTER VIEW bi.vw_ClientesConEdadAlCorte
AS
SELECT c.id_cliente,c.dni,c.nombres,c.apellidos,c.fecha_nacimiento,c.origen_nombre,
       CONVERT(DATE,'20261031') AS fecha_corte,
       DATEDIFF(YEAR,c.fecha_nacimiento,CONVERT(DATE,'20261031'))
        - CASE WHEN DATEADD(YEAR,DATEDIFF(YEAR,c.fecha_nacimiento,CONVERT(DATE,'20261031')),c.fecha_nacimiento)
               > CONVERT(DATE,'20261031') THEN 1 ELSE 0 END AS edad_al_corte
FROM dbo.Cliente c;
GO

/* MEDIDAS DAX sugeridas para Power BI (pegar cada una individualmente):

   Ventas Netas = SUM(FactVentas[venta_neta])
   Unidades Vendidas = SUM(FactVentas[cantidad])
   Margen Bruto = SUM(FactVentas[margen_bruto])
   Margen % = DIVIDE([Margen Bruto],[Ventas Netas])
   Tickets = DISTINCTCOUNT(FactVentas[id_venta])
   Ticket Promedio = DIVIDE([Ventas Netas],[Tickets])
   Visitantes = SUM(FactTraficoDiario[visitantes])
    Compras Tráfico = SUM(FactTraficoDiario[compras])
    Conversión % = DIVIDE([Compras Tráfico],[Visitantes])

   IMPORTANTE: los hechos mensuales y el stock de cierre tienen distinta
   granularidad: no sumarlos a nivel de detalle de venta.
*/

-- 7. Mostrar los conteos y validaciones
SET NOCOUNT ON;
-- Compara con los datos actuales. Los conteos pueden crecer.
SELECT N'Líneas de venta' AS Indicador,
       (SELECT COUNT_BIG(*) FROM dbo.DetalleVenta) AS Origen,
       (SELECT COUNT_BIG(*) FROM dw.FactVentas) AS Datamart
UNION ALL SELECT N'Tráfico diario',
       (SELECT COUNT_BIG(*) FROM dbo.TraficoDiario),
       (SELECT COUNT_BIG(*) FROM dw.FactTraficoDiario)
UNION ALL SELECT N'Contexto mensual',
       (SELECT COUNT_BIG(*) FROM dbo.ContextoSucursalMes),
       (SELECT COUNT_BIG(*) FROM dw.FactContextoMensual)
UNION ALL SELECT N'Inventario',
       (SELECT COUNT_BIG(*) FROM dbo.InventarioActual),
       (SELECT COUNT_BIG(*) FROM dw.FactInventarioActual);

SELECT COUNT_BIG(*) AS VentasConTotalPendienteDeRevisar
FROM dbo.Venta v
LEFT JOIN (SELECT id_venta,SUM(total_linea) AS total
           FROM dbo.DetalleVenta GROUP BY id_venta) d ON d.id_venta=v.id_venta
WHERE d.id_venta IS NULL OR d.total<>v.total_venta;
-- Estos resultados deben ser cero. Ayudan a revisar los datos de origen.
SELECT
    (SELECT COUNT_BIG(*) FROM dbo.Venta v
     JOIN dbo.Empleado e ON e.id_empleado=v.id_empleado
     WHERE v.id_sucursal<>e.id_sucursal) AS VentasConEmpleadoDeOtraSucursal,
    (SELECT COUNT_BIG(*) FROM dbo.DetalleVenta
     WHERE costo_linea<>cantidad*costo_unitario
        OR total_linea<>cantidad*precio_neto_unitario
        OR margen_linea<>total_linea-costo_linea) AS LineasConImportesInconsistentes;

PRINT N'==========================================================';
PRINT N' PLAZAVEA SIMULADO BI - BASE PREPARADA';
PRINT N' Modelo estrella: tablas [dw]; vistas analíticas: [bi]';
PRINT N'==========================================================';
SELECT 'Sucursales' tabla,COUNT_BIG(*) filas FROM dbo.Sucursal
UNION ALL SELECT 'Categorias',COUNT_BIG(*) FROM dbo.Categoria
UNION ALL SELECT 'Productos',COUNT_BIG(*) FROM dbo.Producto
UNION ALL SELECT 'Clientes',COUNT_BIG(*) FROM dbo.Cliente
UNION ALL SELECT 'Empleados',COUNT_BIG(*) FROM dbo.Empleado
UNION ALL SELECT 'Ventas',COUNT_BIG(*) FROM dbo.Venta
UNION ALL SELECT 'Lineas de ventas',COUNT_BIG(*) FROM dbo.DetalleVenta
UNION ALL SELECT 'FactVentas (DW)',COUNT_BIG(*) FROM dw.FactVentas
UNION ALL SELECT 'Dias x sucursal',COUNT_BIG(*) FROM dbo.TraficoDiario
UNION ALL SELECT 'Meses x sucursal',COUNT_BIG(*) FROM dbo.ContextoSucursalMes
UNION ALL SELECT 'Abastecimiento por categoría/mes',COUNT_BIG(*) FROM dbo.AbastecimientoMes
UNION ALL SELECT 'Inventario cierre',COUNT_BIG(*) FROM dbo.InventarioActual;

SELECT TOP (18) sucursal,departamento,
       SUM(ventas_netas) AS ventas_totales,
       SUM(transacciones) AS numero_ventas,
       CONVERT(DECIMAL(8,2),100.0*SUM(transacciones)/NULLIF(SUM(visitantes),0)) AS conversion_pct,
       CONVERT(DECIMAL(12,2),SUM(ventas_netas)/NULLIF(SUM(transacciones),0)) AS ticket_promedio
FROM bi.vw_DiagnosticoSucursalMes
GROUP BY sucursal,departamento ORDER BY ventas_totales DESC;

SELECT id_hipotesis,id_sucursal,problema_simulado,desde,hasta
FROM dbo.HipotesisNegocio ORDER BY id_hipotesis;
GO
-- Validar el formato Gmail y la unicidad del conjunto sintético.
SELECT COUNT_BIG(*) AS TotalClientes,
       COUNT_BIG(CASE WHEN email_ficticio LIKE '%@gmail.com' THEN 1 END) AS ClientesConGmail,
       COUNT(DISTINCT email_ficticio) AS CorreosDistintos
FROM dbo.Cliente;
GO

SET NOEXEC OFF;
GO
