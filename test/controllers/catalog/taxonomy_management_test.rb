require "test_helper"

class Catalog::TaxonomyManagementTest < ActionDispatch::IntegrationTest
  setup do
    @acme = identity_organizations(:acme)
    @category = in_acme { Catalog::Category.create!(name: "Termos") }
  end

  test "an owner builds the three levels and sees the tree" do
    sign_in_as users(:one)

    post subcategories_path("acme"), params: { category_id: @category.id, subcategory: { name: "Acero" } }
    subcategory = in_acme { Catalog::Subcategory.find_by!(name: "Acero") }
    post product_families_path("acme"), params: { subcategory_id: subcategory.id, product_family: { name: "Chicos", comparable_unit: "liter" } }
    assert_redirected_to catalog_path("acme")

    get catalog_path("acme")
    assert_select "section h2", "Termos"
    assert_select "section li li span", "Chicos"
    assert_select "section .pill", I18n.t("catalog.units.liter")
    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.catalog")}/
  end

  test "an owner creates, renames and removes a category" do
    sign_in_as users(:one)

    post categories_path("acme"), params: { category: { name: "Jarras" } }
    jarras = in_acme { Catalog::Category.find_by!(name: "Jarras") }

    patch category_path("acme", jarras), params: { category: { name: "Jarras térmicas" } }
    assert_equal "Jarras térmicas", in_acme { jarras.reload.name }

    delete category_path("acme", jarras)
    assert_not in_acme { Catalog::Category.exists?(jarras.id) }
  end

  test "explains why a level with children is not removed" do
    in_acme { @category.subcategories.create!(name: "Acero") }
    sign_in_as users(:one)

    delete category_path("acme", @category)

    assert_match "subcategorías", flash[:alert]
    assert in_acme { Catalog::Category.exists?(@category.id) }
  end

  test "a repeated name shows the error" do
    sign_in_as users(:one)

    post categories_path("acme"), params: { category: { name: "termos" } }

    assert flash[:alert].present?
    assert_equal 1, in_acme { Catalog::Category.count }
  end

  test "a viewer gets 403 and changes nothing" do
    Identity::Membership.find_by!(user: users(:one), organization: @acme).update!(role: "viewer")
    sign_in_as users(:one)

    get catalog_path("acme")
    assert_response :forbidden

    post categories_path("acme"), params: { category: { name: "Jarras" } }
    assert_response :forbidden

    delete category_path("acme", @category)
    assert_response :forbidden
    assert_equal [ "Termos" ], in_acme { Catalog::Category.pluck(:name) }
  end

  test "records of another organization respond 404" do
    foreign = Current.set(organization: identity_organizations(:globex)) { Catalog::Category.create!(name: "Ajena") }
    sign_in_as users(:one)

    patch category_path("acme", foreign), params: { category: { name: "Robada" } }
    assert_response :not_found

    post subcategories_path("acme"), params: { category_id: foreign.id, subcategory: { name: "Intrusa" } }
    assert_response :not_found
  end

  private
    def in_acme(&block)
      Current.set(organization: @acme, &block)
    end
end
