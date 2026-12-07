require "test_helper"

class Catalog::ProductAttributeScreensTest < ActionDispatch::IntegrationTest
  setup { @acme = identity_organizations(:acme) }

  test "creates materials and brands using the fields the page renders" do
    sign_in_as users(:one)

    submit_form new_material_path("acme"), name: "Vidrio"
    submit_form new_brand_path("acme"), name: "Kallpa"

    Current.set(organization: @acme) do
      assert Catalog::Material.exists?(name: "Vidrio")
      assert Catalog::Brand.exists?(name: "Kallpa")
    end
  end

  test "a repeated brand keeps what was written and explains why" do
    Current.set(organization: @acme) { Catalog::Brand.create!(name: "Kallpa") }
    sign_in_as users(:one)

    post brands_path("acme"), params: { brand: { name: "KALLPA" } }

    assert_response :unprocessable_entity
    assert_select ".alert-bad"
    assert_select "input[name='brand[name]'][value='KALLPA']"
  end

  test "a viewer gets 403" do
    Identity::Membership.find_by!(user: users(:one), organization: @acme).update!(role: "viewer")
    sign_in_as users(:one)

    [ materials_path("acme"), new_brand_path("acme") ].each do |path|
      get path
      assert_response :forbidden
    end
  end

  test "the menu shows materials and brands" do
    sign_in_as users(:one)

    get brands_path("acme")

    assert_select "#sidebar a", text: /#{I18n.t("navigation.items.materials")}/
    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.brands")}/
  end

  private
    # Envía el formulario con los nombres de campo que la página generó.
    def submit_form(path, **values)
      get path
      assert_response :success
      form = css_select("main form").first
      scope = form.css("input[type=text]").first["name"][/\A\w+/]
      values.each_key { |key| assert_select "main form [name='#{scope}[#{key}]']" }

      post form["action"], params: { scope => values }
      assert_response :see_other
    end
end
