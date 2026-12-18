module Records
  # Una página de la lista completa (Query Object): las importaciones de la
  # empresa que cumplen el filtro, de la más reciente a la más antigua.
  #
  # Pagina por cursor (keyset), nunca con OFFSET: el cursor es la fecha y el id
  # de la última fila vista. Las filas sin fecha (la celda vino mal) no se
  # descartan: se ordenan como '-infinity' y quedan al final. Así el orden y el
  # cursor son los del índice records_order, y la página siguiente se busca
  # directo en él.
  #
  #   page = Records::SearchQuery.new.call(filter, after: params[:after])
  #   page.records      # => hasta 50 Records::Record
  #   page.next_cursor  # => "2026-01-09_123", o nil si no hay más
  #   page.total        # => cuántas filas cumplen el filtro, en todas las páginas
  class SearchQuery
    PAGE_SIZE = 50
    # "2026-01-09_123"; una fila sin fecha queda como "_123".
    CURSOR_FORMAT = /\A(?<date>\d{4}-\d{2}-\d{2})?_(?<id>[1-9]\d*)\z/
    # Debe coincidir con la expresión del índice records_order.
    SORT_DATE = "COALESCE(normalized_import_items.declared_on, '-infinity'::date)".freeze
    NO_DATE = "-infinity".freeze

    # total: cuántas filas cumplen el filtro, en todas las páginas.
    Page = Data.define(:records, :next_cursor, :total)

    def initialize(relation = Record.all, page_size: PAGE_SIZE)
      @relation = relation
      @page_size = page_size
    end

    def call(filter, after: nil)
      raise ArgumentError, "el filtro no es válido: #{filter.errors.full_messages.to_sentence}" if filter.invalid?

      scope = filtered(filter)
      records = following(scope, after).order(Arel.sql("#{SORT_DATE} DESC, normalized_import_items.id DESC"))
        .limit(@page_size + 1).to_a
      page = records.first(@page_size)

      Page.new(records: page, next_cursor: (cursor_for(page.last) if records.size > @page_size), total: scope.count)
    end

    private
      def filtered(filter)
        scope = @relation
        scope = scope.where(product_family_id: filter.family_id) if filter.family_id.present?
        scope = scope.where(declared_on: filter.from_date..) if filter.from_date
        scope = scope.where(declared_on: ..filter.to_date) if filter.to_date
        scope = scope.where(supplier_name: filter.supplier) if filter.supplier.present?
        scope = scope.where(origin_country: filter.country) if filter.country.present?
        scope = scope.where(tariff_code: filter.tariff_code) if filter.tariff_code.present?
        scope = scope.where(out_of_market: false) if filter.hide_out_of_market?
        scope = scope.where.not(product_family_id: nil) if filter.classification == "classified"
        scope = scope.where(product_family_id: nil) if filter.classification == "unclassified"
        scope
      end

      # Lo que viene después de la última fila vista, en el orden de la lista.
      # Un cursor mal formado (editado a mano) vuelve a la primera página.
      def following(scope, after)
        match = CURSOR_FORMAT.match(after.to_s)
        return scope unless match && valid_date?(match[:date])

        scope.where("(#{SORT_DATE}, normalized_import_items.id) < (CAST(? AS date), ?)", match[:date] || NO_DATE, match[:id].to_i)
      end

      def cursor_for(record) = "#{record.declared_on&.iso8601}_#{record.id}"

      def valid_date?(text)
        text.nil? || Date.iso8601(text)
      rescue Date::Error
        false
      end
  end
end
