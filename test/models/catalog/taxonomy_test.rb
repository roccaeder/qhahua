require "test_helper"

class Catalog::TaxonomyTest < ActiveSupport::TestCase
  setup { Current.organization = identity_organizations(:acme) }

  test "the name is squished, required and limited" do
    assert_equal "Termos de acero", Catalog::Category.new(name: "  Termos   de acero ").name
    assert_not Catalog::Category.new(name: "  ").valid?
    assert_not Catalog::Category.new(name: "a" * 81).valid?
  end

  test "a name cannot repeat among siblings, ignoring case" do
    category = Catalog::Category.create!(name: "Termos")

    assert_not Catalog::Category.new(name: "TERMOS").valid?
    category.subcategories.create!(name: "Acero")
    assert_not category.subcategories.build(name: "acero").valid?
    assert Catalog::Category.create!(name: "Jarras").subcategories.build(name: "Acero").valid?
  end

  test "another organization can use the same name" do
    Catalog::Category.create!(name: "Termos")

    Current.set(organization: identity_organizations(:globex)) do
      assert Catalog::Category.new(name: "Termos").valid?
    end
  end

  test "a family needs a unit from the list" do
    subcategory = Catalog::Category.create!(name: "Termos").subcategories.create!(name: "Acero")

    assert_not subcategory.product_families.build(name: "Chicos").valid?
    assert_not subcategory.product_families.build(name: "Chicos", comparable_unit: "und").valid?
    assert subcategory.product_families.build(name: "Chicos", comparable_unit: "liter").valid?
  end

  test "a level with children cannot be destroyed" do
    category = Catalog::Category.create!(name: "Termos")
    subcategory = category.subcategories.create!(name: "Acero")
    family = subcategory.product_families.create!(name: "Chicos", comparable_unit: "unit")

    assert_not category.destroy
    assert_not subcategory.destroy
    assert_includes category.errors.full_messages.to_sentence, "subcategorías"
    assert family.destroy
    assert subcategory.reload.destroy
    assert category.reload.destroy
  end

  test "the database rejects a parent from another organization" do
    foreign = Current.set(organization: identity_organizations(:globex)) { Catalog::Category.create!(name: "Ajena") }

    assert_raises(ActiveRecord::InvalidForeignKey) do
      Catalog::Subcategory.insert!({ name: "Intrusa", category_id: foreign.id, organization_id: Current.organization.id })
    end
  end

  test "isolates categories" do
    assert_isolated_between_organizations Catalog::Category, attributes: { name: "Termos" }
  end

  test "isolates subcategories" do
    assert_isolated_between_organizations Catalog::Subcategory,
      attributes: -> { { name: "Acero", category: Catalog::Category.create!(name: "Base") } }
  end

  test "isolates product families" do
    assert_isolated_between_organizations Catalog::ProductFamily, attributes: -> {
      subcategory = Catalog::Category.create!(name: "Base").subcategories.create!(name: "Base")
      { name: "Chicos", comparable_unit: "unit", subcategory: subcategory }
    }
  end
end
