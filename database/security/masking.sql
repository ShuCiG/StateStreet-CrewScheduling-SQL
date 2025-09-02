-- Dynamic Data Masking examples (non‑prod usage recommended)
BEGIN TRY
  ALTER TABLE prod.crew_member ALTER COLUMN first_name ADD MASKED WITH (FUNCTION = 'partial(1,"***",1)');
  ALTER TABLE prod.crew_member ALTER COLUMN last_name  ADD MASKED WITH (FUNCTION = 'partial(1,"***",1)');
END TRY
BEGIN CATCH
  -- Ignore if already masked or unsupported
END CATCH
GO
