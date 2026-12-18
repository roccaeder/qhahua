module Records
  # Qué importaciones quiere ver la persona (Filter Object). No consulta la
  # base: valida lo que llegó en la URL y lo convierte. La pantalla de registros
  # y la descarga a Excel usan el mismo filtro, así ven exactamente lo mismo.
  #
  #   filter = Records::Filter.from_params(params)
  #   filter.valid?          # => false si "desde" es posterior a "hasta"…
  #   filter.to_params       # => { "family_id" => "3", "from" => "2026-01-01" }
  class Filter
    include ActiveModel::Model
    include ActiveModel::Attributes

    KEYS = %w[family_id from to supplier country tariff_code hide_out_of_market classification].freeze
    # Con subcategoría, o sin ella (pendientes de revisión y "no clasificar").
    CLASSIFICATIONS = %w[classified unclassified].freeze
    DATE_FORMAT = /\A\d{4}-\d{2}-\d{2}\z/
    TARIFF_CODE_FORMAT = /\A\d{10}\z/
    ID_FORMAT = /\A[1-9]\d*\z/
    # Una casilla: "1" si está marcada.
    CHECKED = "1".freeze

    # Todo llega como texto desde la URL; se guarda tal cual para poder
    # devolverlo igual en to_params y mostrarlo en el formulario.
    KEYS.each { |key| attribute key, :string }

    validates :family_id, format: { with: ID_FORMAT }, allow_blank: true
    validates :tariff_code, format: { with: TARIFF_CODE_FORMAT }, allow_blank: true
    validates :hide_out_of_market, inclusion: { in: [ CHECKED ] }, allow_blank: true
    validates :classification, inclusion: { in: CLASSIFICATIONS }, allow_blank: true
    validate :dates_are_dates
    validate :from_before_to

    def self.from_params(params)
      new(params.to_h.stringify_keys.slice(*KEYS).transform_values { |value| value.to_s.strip })
    end

    # Solo los filtros elegidos, para la URL y para el pedido de descarga.
    def to_params
      attributes.compact_blank
    end

    def empty? = to_params.empty?

    def hide_out_of_market? = hide_out_of_market == CHECKED

    def from_date = parse_date(from)
    def to_date = parse_date(to)

    def ==(other)
      other.is_a?(Filter) && to_params == other.to_params
    end

    private
      def dates_are_dates
        { from: from, to: to }.each do |name, value|
          errors.add(name, :not_a_date) if value.present? && parse_date(value).nil?
        end
      end

      def from_before_to
        return unless from_date && to_date && from_date > to_date

        errors.add(:to, :before_from)
      end

      # Solo AAAA-MM-DD (lo que envía un campo de fecha); nil si no es una fecha real.
      def parse_date(value)
        return unless value.to_s.match?(DATE_FORMAT)

        Date.iso8601(value)
      rescue Date::Error
        nil
      end
  end
end
