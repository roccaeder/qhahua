require "test_helper"

class Review::RuleImpactQueryTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    Current.organization = @organization
    @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "impacto==")
    unit = Catalog::Unit.create!(name: "Unidad", symbol: "u")
    subcategory = Catalog::Category.create!(name: "Hogar").subcategories.create!(name: "Cajas")
    @family = subcategory.product_families.create!(name: "Almacenamiento", unit: unit)
    @other = subcategory.product_families.create!(name: "Regalo", unit: unit)
    @query = Review::RuleImpactQuery.new
  end

  teardown { Current.reset }

  test "counts the rows with every word, ignoring case, accents and punctuation" do
    item("CAJA DE ALMACENAMIENTO, 30L", fob: 100)
    item("Cája-almacenamiento plástica", fob: 50)
    item("CAJA ORGANIZADORA", fob: 900)
    item("CAJAS ALMACENAMIENTO", fob: 900)
    item("CAJAALMACENAMIENTO", fob: 900)

    impact = @query.call(keywords: "caja almacenamiento", family_id: @family.id)

    assert_equal [ 2, BigDecimal(150) ], [ impact.rows_count, impact.fob_usd ]
  end

  test "rows already in the family or decided by hand do not change" do
    item("CAJA ALMACENAMIENTO", fob: 10, product_family_id: @family.id)
    item("CAJA ALMACENAMIENTO GRANDE", fob: 20, product_family_id: @other.id)
    item("CAJA ALMACENAMIENTO MANUAL", fob: 40)
    Review::DescriptionDecision.create!(description: "CAJA ALMACENAMIENTO MANUAL", product_family_id: @other.id,
      decided_by: users(:one))

    impact = @query.call(keywords: "caja almacenamiento", family_id: @family.id)

    assert_equal [ 1, BigDecimal(20) ], [ impact.rows_count, impact.fob_usd ]
  end

  test "without words nothing changes, and other organizations do not count" do
    Current.set(organization: identity_organizations(:globex)) do
      batch = Ingestion::ImportBatch.create!(uploaded_by: users(:two), file_checksum: "ajeno==")
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: 7, commercial_description: "CAJA ALMACENAMIENTO", fob_usd: 5)
    end

    assert_equal 0, @query.call(keywords: " , ", family_id: @family.id).rows_count
    assert_equal 0, @query.call(keywords: "caja almacenamiento", family_id: @family.id).rows_count
  end

  private
    def item(description, fob:, **attributes)
      Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.unscoped.count + 7,
        commercial_description: description, fob_usd: fob, **attributes)
    end
end
