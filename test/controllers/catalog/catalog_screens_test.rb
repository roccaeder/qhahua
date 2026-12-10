require "test_helper"

class Catalog::CatalogScreensTest < ActionDispatch::IntegrationTest
  setup do
    @acme = identity_organizations(:acme)
    in_acme do
      @category = Catalog::Category.create!(name: "Termos")
      @subcategory = @category.subcategories.create!(name: "Acero")
      @unit = Catalog::Unit.create!(name: "Litro", symbol: "L")
    end
  end

  test "creates in each screen using the fields the page renders" do
    sign_in_as users(:one)

    submit_form new_category_path("acme"), name: "Jarras"
    submit_form new_unit_path("acme"), name: "Docena", symbol: "doc"
    submit_form new_subcategory_path("acme"), name: "Vidrio", category_id: @category.id
    submit_form new_product_family_path("acme"), name: "Chicos", subcategory_id: @subcategory.id, unit_id: @unit.id

    in_acme do
      assert Catalog::Category.exists?(name: "Jarras")
      assert Catalog::Unit.exists?(name: "Docena", symbol: "doc")
      assert_equal @category, Catalog::Subcategory.find_by!(name: "Vidrio").category
      assert_equal @unit, Catalog::ProductFamily.find_by!(name: "Chicos").unit
    end
  end

  test "editing can move a subcategory to another category" do
    other = in_acme { Catalog::Category.create!(name: "Jarras") }
    sign_in_as users(:one)

    submit_form edit_subcategory_path("acme", @subcategory), name: "Acero", category_id: other.id

    assert_redirected_to subcategories_path("acme")
    assert_equal other.id, in_acme { @subcategory.reload.category_id }
  end

  test "each screen lists its own records with their association" do
    in_acme { @subcategory.product_families.create!(name: "Chicos", unit: @unit) }
    sign_in_as users(:one)

    get categories_path("acme")
    assert_select "tbody tr", 1
    assert_select "tbody td", "Termos"
    get subcategories_path("acme")
    assert_select "tbody td", "Termos"
    get product_families_path("acme")
    assert_select "tbody td", "Termos › Acero"
    assert_select "tbody .pill", "Litro"
    get units_path("acme")
    assert_select "tbody td", "L"
    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.units")}/
  end

  test "filters by parent and by name" do
    in_acme { Catalog::Category.create!(name: "Jarras").subcategories.create!(name: "Vidrio") }
    sign_in_as users(:one)

    get subcategories_path("acme", category_id: @category.id)
    assert_select "tbody tr", 1
    get subcategories_path("acme", q: "vid")
    assert_select "tbody td", "Vidrio"
    assert_select "#results-count", "1 subcategoría"
    get subcategories_path("acme", q: "nada")
    assert_select "p", I18n.t("catalog.no_matches")
    assert_select "#results-count", "0 subcategorías"
  end

  test "the filters apply on their own, without a search button" do
    sign_in_as users(:one)

    get subcategories_path("acme")

    assert_select "form[data-controller='autosubmit'] select[data-action='autosubmit#submit']"
    assert_select "form[data-controller='autosubmit'] input[type='submit']", count: 0
  end

  test "a long table offers the next page" do
    in_acme { Catalog::ListQuery::PAGE_SIZE.times { |i| Catalog::Category.create!(name: "Categoría #{i}") } }
    sign_in_as users(:one)

    get categories_path("acme")
    assert_select "tbody tr", Catalog::ListQuery::PAGE_SIZE
    get css_select("a[rel='next']").first["href"]
    assert_select "tbody tr", 1
  end

  test "an invalid form keeps what was written and explains the error" do
    sign_in_as users(:one)

    post categories_path("acme"), params: { category: { name: "termos" } }

    assert_response :unprocessable_entity
    assert_select ".alert-bad"
    assert_select "input[name='category[name]'][value='termos']"
  end

  test "removes a record, or explains why it is in use" do
    sign_in_as users(:one)

    delete category_path("acme", @category)
    assert_match "subcategorías", flash[:alert]
    delete subcategory_path("acme", @subcategory)
    assert_not in_acme { Catalog::Subcategory.exists?(@subcategory.id) }
  end

  test "a family used by loaded imports is kept and explains why" do
    family = in_acme do
      family = Catalog::ProductFamily.create!(name: "Chicos", subcategory: @subcategory, unit: @unit)
      batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "en-uso==")
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: 7, product_family_id: family.id)
      family
    end
    sign_in_as users(:one)

    delete product_family_path("acme", family)

    assert_equal "No se puede quitar: hay importaciones cargadas que lo usan.", flash[:alert]
    assert in_acme { Catalog::ProductFamily.exists?(family.id) }
  end

  test "a viewer gets 403 and changes nothing" do
    Identity::Membership.find_by!(user: users(:one), organization: @acme).update!(role: "viewer")
    sign_in_as users(:one)

    [ categories_path("acme"), new_unit_path("acme"), edit_category_path("acme", @category) ].each do |path|
      get path
      assert_response :forbidden
    end
    post categories_path("acme"), params: { category: { name: "Jarras" } }
    assert_response :forbidden
    delete category_path("acme", @category)
    assert_response :forbidden
    assert_equal [ "Termos" ], in_acme { Catalog::Category.pluck(:name) }
  end

  test "records of another organization are out of reach" do
    foreign = Current.set(organization: identity_organizations(:globex)) { Catalog::Category.create!(name: "Ajena") }
    sign_in_as users(:one)

    get edit_category_path("acme", foreign)
    assert_response :not_found
    post subcategories_path("acme"), params: { subcategory: { name: "Intrusa", category_id: foreign.id } }
    assert_response :unprocessable_entity
  end

  private
    def in_acme(&block)
      Current.set(organization: @acme, &block)
    end

    # Envía el formulario con los nombres de campo que la página generó.
    def submit_form(path, **values)
      get path
      assert_response :success
      form = css_select("main form").first
      scope = form.css("input[type=text]").first["name"][/\A\w+/]
      values.each_key { |key| assert_select "main form [name='#{scope}[#{key}]']" }
      method = form.at_css("input[name=_method]")&.[]("value") || "post"

      process method.to_sym, form["action"], params: { scope => values }
      assert_response :see_other
    end
end
