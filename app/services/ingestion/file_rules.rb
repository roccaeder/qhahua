module Ingestion
  # Qué archivo se acepta como Excel de Veritrade. Se revisa dos veces: antes
  # de firmar la subida a R2 y al registrar el lote, porque el navegador
  # puede saltarse sus propias validaciones.
  module FileRules
    MAX_BYTES = 200.megabytes
    EXTENSION = ".xlsx"
    CONTENT_TYPE = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"

    module_function

    # Result.ok, o Result.failure(:invalid_file_type | :file_too_large).
    #
    # El tipo se decide por la extensión: algunos navegadores no informan el
    # content type de un .xlsx. Que sea un Excel de verdad lo comprueba el
    # worker al abrirlo.
    def check(filename:, byte_size:)
      return Result.failure(:invalid_file_type, extension: EXTENSION) unless filename.to_s.downcase.end_with?(EXTENSION)
      return Result.failure(:file_too_large, max_bytes: MAX_BYTES) unless byte_size.to_i.between?(1, MAX_BYTES)

      Result.ok
    end
  end
end
