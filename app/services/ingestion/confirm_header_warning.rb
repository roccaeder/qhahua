module Ingestion
  # Deja registrado quién confirmó, y cuándo, que la cabecera del Excel
  # declara otra cantidad de registros que los que trae la hoja (por ejemplo,
  # porque el archivo se recortó a propósito).
  class ConfirmHeaderWarning
    def call(batch, user)
      return Result.failure(:nothing_to_confirm) unless batch.header_mismatch?
      return Result.failure(:already_confirmed) if batch.header_warning_confirmed?

      batch.update!(header_warning_confirmed_by: user, header_warning_confirmed_at: Time.current)
      Result.ok(batch)
    end
  end
end
