require "test_helper"

class Catalog::ClassificationRuleTest < ActiveSupport::TestCase
  setup do
    Current.organization = identity_organizations(:acme)
    @family = family_in_current_organization
  end

  test "keywords do not repeat, ignoring case and accents" do
    Catalog::ClassificationRule.create!(name: "Termo", product_family: @family)

    rule = Catalog::ClassificationRule.new(name: " TÉRMO ", product_family: @family)
    assert_not rule.valid?
    assert rule.errors.added?(:name, :taken)
  end

  test "a rule needs a family of the same organization" do
    foreign = Current.set(organization: identity_organizations(:globex)) { family_in_current_organization }

    assert_not Catalog::ClassificationRule.new(name: "termo").valid?
    assert_not Catalog::ClassificationRule.new(name: "termo", product_family_id: foreign.id).valid?
    assert_raises(ActiveRecord::InvalidForeignKey) do
      Catalog::ClassificationRule.insert!({ name: "termo", match_key: "termo", product_family_id: foreign.id, organization_id: Current.organization.id })
    end
  end

  test "a family with rules cannot be removed" do
    Catalog::ClassificationRule.create!(name: "termo", product_family: @family)

    assert_not @family.destroy
    assert_includes @family.errors.full_messages.to_sentence, "reglas"
  end

  test "renaming a rule refreshes its key" do
    rule = Catalog::ClassificationRule.create!(name: "termo", product_family: @family)

    assert rule.update(name: "Termo de Acero")
    assert_equal "termo de acero", rule.match_key
  end

  test "a single generic word is blocked, with another word it is allowed" do
    rule = Catalog::ClassificationRule.new(name: " CAJAS ", product_family: @family)

    assert_not rule.valid?
    assert rule.errors.added?(:name, :generic, word: "cajas")
    assert Catalog::ClassificationRule.new(name: "caja almacenamiento", product_family: @family).valid?
    assert Catalog::ClassificationRule.new(name: "termo", product_family: @family).valid?
  end

  test "another organization can use the same keywords" do
    Catalog::ClassificationRule.create!(name: "termo", product_family: @family)

    Current.set(organization: identity_organizations(:globex)) do
      assert Catalog::ClassificationRule.new(name: "termo", product_family: family_in_current_organization).valid?
    end
  end

  test "isolates classification rules" do
    assert_isolated_between_organizations Catalog::ClassificationRule,
      attributes: -> { { name: "termo", product_family: family_in_current_organization } }
  end

  private
    def family_in_current_organization
      subcategory = Catalog::Category.create!(name: "Termos").subcategories.create!(name: "Acero")
      subcategory.product_families.create!(name: "Chicos", unit: Catalog::Unit.create!(name: "Unidad", symbol: "und"))
    end
end
