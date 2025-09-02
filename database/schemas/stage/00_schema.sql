IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'stage')
    EXEC('CREATE SCHEMA stage AUTHORIZATION dbo;');
GO
