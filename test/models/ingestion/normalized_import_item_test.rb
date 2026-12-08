require "test_helper"

class Ingestion::NormalizedImportItemTest < ActiveSupport::TestCase
  teardown { Current.reset }

  test "isolates organizations" do
    assert_isolated_between_organizations Ingestion::NormalizedImportItem, attributes: -> {
      batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "aislamiento==")
      { import_batch: batch, excel_row: 7 }
    }
  end

  test "cannot point to a product family of another organization" do
    Current.organization = identity_organizations(:acme)
    batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "familia==")
    foreign_family = Current.set(organization: Identity::Organization.create!(name: "Otra")) do
      category = Catalog::Category.create!(name: "Menaje")
      subcategory = Catalog::Subcategory.create!(name: "Termos", category: category)
      Catalog::ProductFamily.create!(name: "Termo", subcategory: subcategory, unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end

    assert_raises(ActiveRecord::InvalidForeignKey) do
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: 7, product_family_id: foreign_family.id)
    end
  end
end
