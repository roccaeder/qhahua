module Records
  # Una importación tal como la muestra la lista: montos con Money (nunca
  # Float), fechas cortas y la familia por su nombre. La vista no formatea nada.
  #
  #   row = RecordPresenter.new(record, family_labels: { 3 => "Menaje › Termos › Termo" })
  #   row.fob      # => "US$ 1.234,58"
  #   row.quantity # => "1.200 u"
  class RecordPresenter
    include ActionView::Helpers::NumberHelper

    DATE_FORMAT = "%d-%b-%Y".freeze
    # Las cantidades de Veritrade traen hasta 3 decimales.
    QUANTITY_PRECISION = 3
    MISSING = "–".freeze

    delegate :id, :commercial_description, :supplier_name, :origin_country, :tariff_code, :out_of_market?, to: :@record

    def initialize(record, family_labels:)
      @record = record
      @family_labels = family_labels
    end

    def declared_on
      @record.declared_on ? I18n.l(@record.declared_on, format: DATE_FORMAT) : MISSING
    end

    def family
      @family_labels.fetch(@record.product_family_id) { I18n.t("records.unclassified") }
    end

    def fob = money(@record.fob_usd)
    def cif = money(@record.cif_usd)

    def quantity
      return MISSING unless @record.quantity_1

      amount = number_with_precision(@record.quantity_1, precision: QUANTITY_PRECISION, strip_insignificant_zeros: true,
        delimiter: I18n.t("number.format.delimiter"))
      [ amount, @record.unit_1 ].compact.join(" ")
    end

    private
      def money(amount) = amount ? Money.usd(amount).to_s : MISSING
  end
end
