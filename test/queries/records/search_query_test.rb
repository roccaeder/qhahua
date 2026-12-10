require "test_helper"

class Records::SearchQueryTest < ActiveSupport::TestCase
  setup do
    Current.organization = identity_organizations(:acme)
    @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "registros==")
  end

  teardown { Current.reset }

  test "lists the most recent first and the rows without a date at the end" do
    old = item(on: "2026-01-05")
    no_date = item(on: nil)
    recent = item(on: "2026-03-01")

    assert_equal [ recent, old, no_date ].map(&:id), ids(search)
  end

  test "pages by cursor without repeating or skipping rows, including the ones without a date" do
    march = 3.times.map { item(on: "2026-03-01") }
    january = item(on: "2026-01-05")
    no_date = 3.times.map { item(on: nil) }
    # Más reciente primero; en el mismo día y entre las sin fecha, el id mayor primero.
    expected = march.reverse + [ january ] + no_date.reverse
    query = Records::SearchQuery.new(page_size: 2)

    seen = []
    totals = []
    cursor = nil
    loop do
      page = query.call(Records::Filter.new, after: cursor)
      seen.concat(page.records.map(&:id))
      totals << page.total
      break unless (cursor = page.next_cursor)
    end

    assert_equal expected.map(&:id), seen
    assert_equal [ 7 ], totals.uniq, "el total cuenta todas las páginas, no solo la actual"
  end

  test "applies every filter" do
    family = product_family
    match = item(on: "2026-02-10", product_family_id: family.id, supplier_name: "PROVEEDOR ANDINO", origin_country: "CHINA", tariff_code: "3924109000")
    item(on: "2026-02-10", product_family_id: family.id, supplier_name: "OTRO", origin_country: "CHINA", tariff_code: "3924109000")
    item(on: "2025-12-31", product_family_id: family.id, supplier_name: "PROVEEDOR ANDINO", origin_country: "CHINA", tariff_code: "3924109000")
    item(on: nil, product_family_id: family.id, supplier_name: "PROVEEDOR ANDINO", origin_country: "CHINA", tariff_code: "3924109000")

    filter = Records::Filter.from_params("family_id" => family.id.to_s, "from" => "2026-01-01", "to" => "2026-12-31",
      "supplier" => "PROVEEDOR ANDINO", "country" => "CHINA", "tariff_code" => "3924109000")

    page = search(filter)
    assert_equal [ match.id ], ids(page)
    assert_equal 1, page.total
  end

  test "a cursor edited by hand goes back to the first page" do
    first = item(on: "2026-03-01")

    assert_equal [ first.id ], ids(search(after: "2026-02-31_1"))
    assert_equal [ first.id ], ids(search(after: "cualquier cosa"))
  end

  test "an invalid filter never reaches the database" do
    assert_raises(ArgumentError) { search(Records::Filter.from_params("from" => "ayer")) }
  end

  test "never sees rows of another organization" do
    mine = item(on: "2026-01-05")
    Current.set(organization: identity_organizations(:globex)) do
      batch = Ingestion::ImportBatch.create!(uploaded_by: users(:two), file_checksum: "ajeno==")
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: 7, declared_on: "2026-01-06")
    end

    assert_equal [ mine.id ], ids(search)
    Current.set(organization: identity_organizations(:globex)) { assert_equal 1, search.records.size }
  end

  test "the records are read only" do
    item(on: "2026-01-05")

    assert_raises(ActiveRecord::ReadOnlyRecord) { search.records.first.update!(supplier_name: "cambiado") }
  end

  test "never uses OFFSET" do
    item(on: "2026-01-05")
    queries = []
    subscriber = ->(*, payload) { queries << payload[:sql] }

    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      search(after: "2026-03-01_#{Records::Record.maximum(:id) + 1}")
    end

    assert_no_match(/OFFSET/i, queries.join)
  end

  test "the next page is searched directly in the records index, without sorting" do
    item(on: "2026-01-05")
    connection = Records::Record.connection
    queries = []
    subscriber = ->(*, payload) { queries << payload if payload[:sql].include?("normalized_import_items") }
    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") { search(after: "2026-03-01_10") }
    sql, binds = queries.find { |query| query[:sql].include?("LIMIT") }.values_at(:sql, :binds)

    plan = Records::Record.transaction do
      # Con pocas filas Postgres prefiere leer la tabla entera; se desactiva
      # para comprobar que el índice sirve para este orden y este cursor.
      connection.execute("SET LOCAL enable_seqscan = off")
      connection.exec_query("EXPLAIN #{sql}", "EXPLAIN", binds).rows.flatten.join("\n")
    end

    assert_match "Index Scan using index_normalized_import_items_records_order", plan
    # El cursor es condición del índice (salta directo a la página), no un filtro fila por fila.
    assert_match(/Index Cond: .*ROW\(COALESCE\(declared_on/, plan)
    assert_no_match(/\bSort\b/, plan)
  end

  private
    def search(filter = Records::Filter.new, after: nil)
      Records::SearchQuery.new.call(filter, after: after)
    end

    def ids(page) = page.records.map(&:id)

    def item(on:, **attributes)
      Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.count + 7, declared_on: on, **attributes)
    end

    def product_family
      category = Catalog::Category.create!(name: "Menaje")
      subcategory = Catalog::Subcategory.create!(name: "Termos", category: category)
      Catalog::ProductFamily.create!(name: "Termo", subcategory: subcategory, unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end
end
