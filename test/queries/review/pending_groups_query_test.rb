require "test_helper"

class Review::PendingGroupsQueryTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    Current.organization = @organization
    @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "revision==")
    @family = Catalog::Category.create!(name: "Hogar").subcategories.create!(name: "Cajas")
      .product_families.create!(name: "Organizadoras", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    @query = Review::PendingGroupsQuery.new
  end

  teardown { Current.reset }

  test "lists the pending groups from most to least FOB" do
    item("caja organizadora", "CAJA ORGANIZADORA, 30L", fob: 100)
    item("caja organizadora", "CAJA ORGANIZADORA, 12L", fob: 50)
    item("alineador", "ALINEADOR DENTAL", fob: 900)

    groups = @query.call.records

    assert_equal [ "alineador", "caja organizadora" ], groups.map(&:name)
    assert_equal [ 1, 2 ], groups.map(&:rows_count)
    assert_equal BigDecimal(150), groups.last.fob_usd
  end

  test "pages by cursor without repeating or skipping groups, even with equal FOB or none" do
    item("caja", "CAJA", fob: 300)
    item("bandeja_a", "BANDEJA A", fob: 100)
    item("bandeja_b", "BANDEJA B", fob: 100)
    item("sin fob", "SIN FOB", fob: nil)
    query = Review::PendingGroupsQuery.new(page_size: 2)

    names, sql, cursor = [], [], nil
    ActiveSupport::Notifications.subscribed(->(*, payload) { sql << payload[:sql] }, "sql.active_record") do
      loop do
        page = query.call(after: cursor)
        names.concat(page.records.map(&:name))
        break unless (cursor = page.next_cursor)
      end
    end

    assert_equal [ "caja", "bandeja_b", "bandeja_a", "sin fob" ], names
    assert sql.none? { |statement| statement.include?("OFFSET") }
  end

  test "a malformed cursor goes back to the first page" do
    item("caja", "CAJA", fob: 300)

    assert_equal [ "caja" ], @query.call(after: "editado a mano").records.map(&:name)
  end

  test "the summary counts the whole queue and the classified FOB" do
    item("caja", "CAJA, 30L", fob: 100)
    item("caja", "CAJA, 12L", fob: 50)
    item("alineador", "ALINEADOR", fob: 200)
    item(nil, "TERMO", fob: 650, product_family_id: @family.id, review_reason: nil)
    Review::DescriptionDecision.create!(description: "ALINEADOR", product_family_id: @family.id, decided_by: users(:one))
    Review::ReviewDecision.create!(user: users(:one), description_group: "alineador", product_family_id: @family.id,
      descriptions_count: 1, rows_count: 1)

    summary = Review::PendingGroupsQuery.new(page_size: 1).summary

    assert_equal [ 1, 2, BigDecimal(150) ], [ summary.groups_count, summary.rows_count, summary.fob_usd ]
    assert_equal BigDecimal("0.85"), summary.classified_share
    assert_equal 1, summary.decisions_count
    assert_equal 1, @query.groups_count
  end

  test "a group left unclassified is reviewed but not classified" do
    item("caja", "CAJA, 30L", fob: 100)
    item("repuesto", "REPUESTO", fob: 300)
    Review::DescriptionDecision.create!(description: "REPUESTO", product_family_id: nil, decided_by: users(:one))

    summary = @query.summary

    assert_equal [ 1, BigDecimal(100) ], [ summary.groups_count, summary.fob_usd ]
    assert_equal 0, summary.classified_share
  end

  test "without imports the classified share is zero" do
    assert_equal 0, @query.summary.classified_share
  end

  test "a suggested group carries its family and confidence" do
    item("caja organizadora", "CAJA ORGANIZADORA", review_reason: "suggested",
      candidate_family_ids: [ @family.id ], classification_confidence: 0.72)

    group = @query.find("caja organizadora")

    assert_equal @family.id, group.suggested_family_id
    assert_equal BigDecimal("0.72"), group.confidence
  end

  test "a new group has no suggestion" do
    item("alineador", "ALINEADOR DENTAL")

    assert_nil @query.find("alineador").suggested_family_id
  end

  test "classified rows and rows without a group are not pending" do
    item("caja organizadora", "CAJA", product_family_id: @family.id, review_reason: nil)
    item(nil, "SIN GRUPO")

    assert_empty @query.call.records
  end

  test "a decided description leaves the queue before the worker reclassifies it" do
    item("caja organizadora", "CAJA ORGANIZADORA, 30L")
    item("caja organizadora", "CAJA ORGANIZADORA, 12L")
    Review::DescriptionDecision.create!(description: "CAJA ORGANIZADORA, 30L", product_family_id: @family.id,
      decided_by: users(:one))

    assert_equal [ "CAJA ORGANIZADORA, 12L" ], @query.descriptions("caja organizadora")
    assert_equal 1, @query.rows_count("caja organizadora")
  end

  test "an empty description is remembered as an empty text" do
    item("sin descripción", nil)

    assert_equal [ "" ], @query.descriptions("sin descripción")
  end

  test "examples are every description of the group, from most to least FOB" do
    7.times { |i| item("caja", "CAJA #{i}", fob: i) }
    item("caja", nil, fob: 100)

    examples = @query.examples("caja")

    assert_equal [ "", "CAJA 6" ], examples.first(2).map(&:description)
    assert_equal 8, examples.size
  end

  test "rows can be counted for some descriptions of the group" do
    item("caja", "CAJA A")
    item("caja", "CAJA A")
    item("caja", "CAJA B")

    assert_equal 2, @query.rows_count("caja", descriptions: [ "CAJA A" ])
    assert_equal 3, @query.rows_count("caja")
  end

  test "another organization's groups are not listed" do
    item("alineador", "ALINEADOR DENTAL")

    Current.set(organization: identity_organizations(:globex)) do
      assert_empty Review::PendingGroupsQuery.new.call.records
    end
  end

  private
    def item(group, description, fob: 10, **attributes)
      Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.unscoped.count + 7,
        description_group: group, commercial_description: description, fob_usd: fob,
        classification_method: group && "group", review_reason: "unclassified", **attributes)
    end
end
