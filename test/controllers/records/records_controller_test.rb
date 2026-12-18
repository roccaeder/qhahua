require "test_helper"

class Records::RecordsControllerTest < ActionDispatch::IntegrationTest
  setup do
    Current.set(organization: identity_organizations(:acme)) do
      @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "registros==")
      @family = Catalog::Category.create!(name: "Menaje").subcategories.create!(name: "Termos")
        .product_families.create!(name: "Termo", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end
  end

  test "lists the records with money, dates and the family name, in a Turbo Frame" do
    item(declared_on: "2026-01-09", product_family_id: @family.id, fob_usd: BigDecimal("1234.575"), cif_usd: 1300,
      quantity_1: 1200, unit_1: "u", origin_country: "CHINA", commercial_description: "TERMO ACERO 500ML")
    sign_in_as users(:one)

    get records_path("acme")

    assert_response :success
    assert_select "turbo-frame#records[data-turbo-action='advance'] tbody tr", 1
    assert_select "tbody td", "09-ene-2026"
    assert_select "tbody td", "Menaje › Termos › Termo"
    assert_select "tbody td.num", "US$ 1.234,58"
    assert_select "tbody td.num", "1.200 u"
    assert_select "#records-count", "1 registro"
    assert_select "form#records-filters[data-turbo-frame='records'] select[name='country'] option", text: "CHINA"
    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.records")}/
  end

  test "filters by the URL and keeps the filter in the form and the next page" do
    2.times { item(declared_on: "2026-02-01", origin_country: "CHINA") }
    item(declared_on: "2026-02-01", origin_country: "PERU")
    sign_in_as users(:one)

    get records_path("acme", country: "CHINA")

    assert_select "tbody tr", 2
    assert_select "select[name='country'] option[selected]", "CHINA"
  end

  test "an out of market record keeps its family and FOB and shows the mark" do
    item(commercial_description: "TERMO ESCOLAR", product_family_id: @family.id, fob_usd: 50, out_of_market: true)
    item(commercial_description: "TERMO DE ACERO", product_family_id: @family.id, fob_usd: 70)
    sign_in_as users(:one)

    get records_path("acme")

    assert_select "tbody tr", 2
    assert_select "tbody tr .pill-warn", count: 1, text: I18n.t("records.records.index.out_of_market")
    assert_select "tbody tr:has(.pill-warn) td", text: /Menaje › Termos › Termo/
    assert_select "tbody tr:has(.pill-warn) td", text: "US$ 50,00"
  end

  test "the Excel button carries the filter being viewed, and out of market rows can be hidden" do
    item(commercial_description: "TERMO ESCOLAR", origin_country: "CHINA", out_of_market: true)
    item(commercial_description: "TERMO DE ACERO", origin_country: "CHINA")
    sign_in_as users(:one)

    get records_path("acme", country: "CHINA", hide_out_of_market: "1")

    assert_select "tbody tr", 1
    assert_select "#records-filters input[type='checkbox'][name='hide_out_of_market'][checked]"
    assert_select "form#export-form[action='#{exports_path("acme")}']" do
      assert_select "input[name='country'][value='CHINA']"
      assert_select "input[name='hide_out_of_market'][value='1']"
    end
    assert_select "#export-status"
  end

  test "shows only classified or only unclassified records, and the Excel carries it" do
    item(commercial_description: "TERMO DE ACERO", product_family_id: @family.id)
    item(commercial_description: "REPUESTO SUELTO")
    sign_in_as users(:one)

    get records_path("acme", classification: "unclassified")

    assert_select "tbody tr", 1
    assert_select "tbody td", text: "REPUESTO SUELTO"
    assert_select "#records-filters select[name='classification'] option[selected][value='unclassified']"
    assert_select "form#export-form input[name='classification'][value='unclassified']"

    get records_path("acme", classification: "classified")

    assert_select "tbody tr", 1
    assert_select "tbody td", text: "Menaje › Termos › Termo"
  end

  test "an invalid filter shows its errors and no table" do
    item(declared_on: "2026-02-01")
    sign_in_as users(:one)

    get records_path("acme", from: "2026-03-01", to: "2026-01-01")

    assert_response :success
    assert_select "turbo-frame#records .alert-bad li", /Hasta debe ser igual o posterior/
    assert_select "table", count: 0
  end

  test "the next page keeps the filter" do
    sign_in_as users(:one)
    (Records::SearchQuery::PAGE_SIZE + 1).times { item(declared_on: "2026-02-01", origin_country: "CHINA") }

    get records_path("acme", country: "CHINA")

    next_link = css_select("a[rel='next']").first["href"]
    assert_match "country=CHINA", next_link
    get next_link
    assert_select "tbody tr", 1
  end

  test "without records invites to upload an Excel" do
    sign_in_as users(:one)

    get records_path("acme")

    assert_select "turbo-frame#records a[href='#{import_batches_path("acme")}']"
  end

  test "a viewer sees the records" do
    Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: "viewer")
    sign_in_as users(:two)

    get records_path("acme")

    assert_response :success
  end

  test "another organization's records are not reachable" do
    sign_in_as users(:one)

    get records_path("globex")

    assert_response :not_found
  end

  private
    def item(**attributes)
      Current.set(organization: identity_organizations(:acme)) do
        Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.unscoped.count + 7, **attributes)
      end
    end
end
