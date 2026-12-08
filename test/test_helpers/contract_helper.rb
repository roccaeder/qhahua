# Comprueba que un payload que arma Rails cumple su contrato en contracts/.
# Python valida con jsonschema al recibir; aquí basta un test, sin gemas:
#
#   assert_matches_contract :ingest, payload  # el hash que Rails deja en pipeline_jobs
#
# Entiende solo las reglas que usan los contratos hoy. Si un contrato agrega
# otra (pattern, enum…), contract_failures lo avisa en vez de ignorarla.
module ContractHelper
  CONTRACTS_DIR = Rails.root.join("contracts")
  WHOLE_PAYLOAD = "(payload)"
  DOCUMENTATION_KEYWORDS = %w[$schema $id title description].freeze
  OBJECT_KEYWORDS = %w[type required additionalProperties properties].freeze
  TYPES = { "integer" => Integer, "string" => String }.freeze
  VALUE_RULES = {
    "type" => ->(expected, value) { value.is_a?(TYPES.fetch(expected)) },
    "const" => ->(expected, value) { value == expected },
    "minimum" => ->(expected, value) { value.is_a?(Numeric) && value >= expected },
    "minLength" => ->(expected, value) { value.is_a?(String) && value.length >= expected }
  }.freeze

  def assert_matches_contract(kind, payload)
    failures = contract_failures(kind, payload)
    assert_empty failures, "El payload no cumple contracts/#{kind}.schema.json en: #{failures.join(", ")}"
  end

  # Nombres de los campos que no cumplen, ordenados; vacío si cumple.
  def contract_failures(kind, payload)
    schema = contract_schema(kind)
    payload = payload.as_json
    return [ WHOLE_PAYLOAD ] unless payload.is_a?(Hash)

    properties = schema.fetch("properties")
    missing = schema.fetch("required") - payload.keys
    unknown = schema["additionalProperties"] == false ? payload.keys - properties.keys : []
    invalid = payload.select { |name, value| properties.key?(name) && !valid_value?(properties[name], value) }.keys
    (missing + unknown + invalid).uniq.sort
  end

  private
    def contract_schema(kind)
      schema = JSON.parse(CONTRACTS_DIR.join("#{kind}.schema.json").read)
      ensure_known_keywords!(schema.keys, DOCUMENTATION_KEYWORDS + OBJECT_KEYWORDS)
      schema.fetch("properties").each_value { |rules| ensure_known_keywords!(rules.keys, DOCUMENTATION_KEYWORDS + VALUE_RULES.keys) }
      schema
    end

    def ensure_known_keywords!(keywords, known)
      unknown = keywords - known
      raise ArgumentError, "ContractHelper no entiende #{unknown.join(", ")}: agrégalo aquí antes de usarlo en un contrato" if unknown.any?
    end

    def valid_value?(rules, value)
      rules.except(*DOCUMENTATION_KEYWORDS).all? { |keyword, expected| VALUE_RULES.fetch(keyword).call(expected, value) }
    end
end

ActiveSupport.on_load(:active_support_test_case) { include ContractHelper }
