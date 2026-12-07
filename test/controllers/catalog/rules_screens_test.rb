require "test_helper"

class Catalog::RulesScreensTest < ActionDispatch::IntegrationTest
  setup do
    @acme = identity_organizations(:acme)
    in_acme do
      subcategory = Catalog::Category.create!(name: "Termos").subcategories.create!(name: "Acero")
      unit = Catalog::Unit.create!(name: "Unidad", symbol: "und")
      @small = subcategory.product_families.create!(name: "Chicos", unit: unit)
      @large = subcategory.product_families.create!(name: "Grandes", unit: unit)
    end
  end

  test "creates a rule using the fields the page renders" do
    sign_in_as users(:one)

    submit_form new_classification_rule_path("acme"), name: "termo de comida", product_family_id: @small.id

    in_acme do
      assert_equal @small, Catalog::ClassificationRule.find_by!(name: "termo de comida").product_family
    end
  end

  test "lists rules with their full family path and filters by family" do
    in_acme do
      Catalog::ClassificationRule.create!(name: "termo chico", product_family: @small)
      Catalog::ClassificationRule.create!(name: "termo grande", product_family: @large)
    end
    sign_in_as users(:one)

    get classification_rules_path("acme", product_family_id: @small.id)

    assert_select "tbody tr", 1
    assert_select "tbody td", "Termos › Acero › Chicos"
  end

  test "a repeated rule keeps what was written and explains why" do
    in_acme { Catalog::ClassificationRule.create!(name: "térmo", product_family: @small) }
    sign_in_as users(:one)

    post classification_rules_path("acme"), params: { classification_rule: { name: "TERMO", product_family_id: @large.id } }

    assert_response :unprocessable_entity
    assert_select ".alert-bad"
    assert_select "input[name='classification_rule[name]'][value='TERMO']"
  end

  test "a viewer gets 403" do
    Identity::Membership.find_by!(user: users(:one), organization: @acme).update!(role: "viewer")
    sign_in_as users(:one)

    [ classification_rules_path("acme"), new_classification_rule_path("acme") ].each do |path|
      get path
      assert_response :forbidden
    end
  end

  test "the menu shows rules" do
    sign_in_as users(:one)

    get classification_rules_path("acme")

    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.classification_rules")}/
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

      post form["action"], params: { scope => values }
      assert_response :see_other
    end
end
