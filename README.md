PLAZAVEA | GUÍA PARA SQL SERVER

El paquete sigue los archivos de la cafetería. El origen queda en
plazaveasimulacionbi y los ETL de esta carpeta cargan un datamart aparte
llamado PlazaVea_DM. El SQL completo de PlazaVea sigue siendo el de siempre.

PRIMERA VEZ

1. Abre SQL Server Management Studio (SSMS) y conéctate a tu servidor.
2. Si todavía no tienes plazaveasimulacionbi, abre
   PlazaVeaSimuladoBI_Completo.sql y presiona F5.
3. Abre PlazaVea_Datamart_SQLServer.sql y presiona F5. Crea PlazaVea_DM
   y sus tablas del modelo estrella. En el panel izquierdo, haz clic
   derecho en Bases de datos y elige Actualizar para verla.
4. Abre ETL_Procedimiento_PlazaVea.sql y presiona F5. Este archivo hace
   la primera carga con INSERT. Al terminar verás los conteos, los totales
   y ejemplos de las tablas en la pestaña Resultados.

PARA VOLVER A CARGAR DESPUÉS DE UN CAMBIO

1. Haz los cambios en las tablas de origen de plazaveasimulacionbi.
2. Abre ETL_Proceso_Almacenado_PlazaVea.sql y presiona F5. El archivo
   guarda el procedimiento y lo ejecuta. Borra y vuelve a llenar las
   tablas de análisis de PlazaVea_DM dentro de una transacción. Si falla
   la carga, SQL Server revierte los cambios del datamart.
3. Revisa la pestaña Resultados. Si no ves las cuadrículas, presiona
   Ctrl+D. Para volver a ejecutar solo el procedimiento guardado:

   USE [PlazaVea_DM];
   EXEC dbo.usp_ETL_CargaCompleta_PlazaVea;

Para respaldar tus datos de origen, ejecuta Copia_de_Seguridad_PlazaVea.sql.
El script muestra dónde se guardó el archivo .bak de plazaveasimulacionbi.

PlazaVea_DM es la base para consultar esta carga. El informe de Power BI
que ya apunta a las tablas dw de plazaveasimulacionbi sigue usando esa
conexión.
