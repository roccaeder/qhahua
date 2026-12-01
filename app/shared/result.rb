# Respuesta de un servicio o fachada: éxito con un valor, o falla con un código.
#
#   result = Ingestion.register_batch(...)
#   if result.success?
#     redirect_to result.value
#   else
#     flash.now[:alert] = t("errors.#{result.error}")
#   end
#
# Las fallas esperadas (dato inválido, archivo duplicado, sin permiso) se devuelven
# como Result.failure. Las excepciones quedan para lo realmente inesperado.
class Result
  # Se lanza al pedir el valor de una falla, para no seguir con un nil silencioso.
  class NoValue < StandardError; end

  attr_reader :error, :details

  def self.ok(value = nil)
    new(success: true, value: value)
  end

  def self.failure(error, details = {})
    raise ArgumentError, "error must be a Symbol, got #{error.inspect}" unless error.is_a?(Symbol)

    new(success: false, error: error, details: details)
  end

  private_class_method :new

  def initialize(success:, value: nil, error: nil, details: {})
    @success = success
    @value = value
    @error = error
    @details = details.dup.freeze
    freeze
  end

  def success?
    @success
  end

  def failure?
    !@success
  end

  def value
    raise NoValue, "cannot read the value of a failed result (error: #{error.inspect})" if failure?

    @value
  end
end
