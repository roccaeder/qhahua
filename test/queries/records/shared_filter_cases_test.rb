require "test_helper"

# Los mismos casos que recorre pipeline/tests/exports/test_records_filter.py:
# la pantalla y el Excel deben traer exactamente las mismas filas.
class Records::SharedFilterCasesTest < ActiveSupport::TestCase
  FIXTURE = JSON.parse(Rails.root.join("contracts/fixtures/records_filter.json").read)

  setup do
    @organization = identity_organizations(:acme)
    Current.organization = @organization
    batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "filtro-compartido==")
    @family = Catalog::Category.create!(name: "Menaje").subcategories.create!(name: "Termos")
      .product_families.create!(name: "Termo", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    FIXTURE["rows"].each.with_index(7) do |row, excel_row|
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: excel_row,
        commercial_description: row["ref"], declared_on: row["declared_on"], supplier_name: row["supplier_name"],
        origin_country: row["origin_country"], tariff_code: row["tariff_code"], out_of_market: row["out_of_market"],
        product_family_id: (@family.id if row["classified"]))
    end
  end

  teardown { Current.reset }

  FIXTURE["cases"].each do |example|
    test "same rows as Python: #{example["name"]}" do
      params = example["filter"].transform_values { |value| value == "@family" ? @family.id.to_s : value }
      filter = Records::Filter.from_params(params)

      page = Records::SearchQuery.new(page_size: FIXTURE["rows"].size).call(filter)

      assert_equal example["expected"], page.records.map(&:commercial_description)
    end
  end
end
