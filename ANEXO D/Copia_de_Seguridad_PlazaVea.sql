USE [master];
GO
IF DB_ID(N'plazaveasimulacionbi') IS NULL
    THROW 51300, N'No existe plazaveasimulacionbi.', 1;

DECLARE @carpeta nvarchar(4000) =
    CONVERT(nvarchar(4000), SERVERPROPERTY('InstanceDefaultBackupPath'));

IF NULLIF(@carpeta,N'') IS NULL
    THROW 51301, N'SQL Server no informó una carpeta predeterminada de respaldo.', 1;

IF RIGHT(@carpeta,1) NOT IN (N'\',N'/')
    SET @carpeta += CASE WHEN CHARINDEX(N'/',@carpeta)>0 THEN N'/' ELSE N'\' END;

DECLARE @archivo nvarchar(4000) = @carpeta
    + N'plazaveasimulacionbi_' + CONVERT(nvarchar(36),NEWID()) + N'.bak';

BACKUP DATABASE [plazaveasimulacionbi] TO DISK=@archivo
    WITH COPY_ONLY, CHECKSUM, STATS=10;
RESTORE VERIFYONLY FROM DISK=@archivo WITH CHECKSUM;
SELECT @archivo AS RutaDeLaCopia;
GO
