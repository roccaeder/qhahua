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

  test "a family needs a subcategory and a unit" do
    subcategory = Catalog::Category.create!(name: "Termos").subcategories.create!(name: "Acero")

    assert_not subcategory.product_families.build(name: "Chicos").valid?
    assert_not Catalog::ProductFamily.new(name: "Chicos", unit: litre).valid?
    assert subcategory.product_families.build(name: "Chicos", unit: litre).valid?
  end

  test "a unit needs a name and a symbol that do not repeat" do
    litre

    assert_not Catalog::Unit.new(name: "litro", symbol: "lt").valid?
    assert_not Catalog::Unit.new(name: "Litros", symbol: "l").valid?
    assert_not Catalog::Unit.new(name: "Docena").valid?
    assert Catalog::Unit.new(name: "Docena", symbol: "doc").valid?
  end

  test "a unit in use cannot be destroyed" do
    subcategory = Catalog::Category.create!(name: "Termos").subcategories.create!(name: "Acero")
    subcategory.product_families.create!(name: "Chicos", unit: litre)

    assert_not litre.destroy
    assert_includes litre.errors.full_messages.to_sentence, "existen subcategorías"
  end

  test "cannot be associated with records of another organization" do
    foreign = Current.set(organization: identity_organizations(:globex)) { Catalog::Category.create!(name: "Ajena") }
    own = Catalog::Category.create!(name: "Propia").subcategories.create!(name: "Acero")

    assert_not own.update(category_id: foreign.id)
    assert_not Catalog::Subcategory.new(name: "Intrusa", category_id: foreign.id).valid?
  end

  test "a level with children cannot be destroyed" do
    category = Catalog::Category.create!(name: "Termos")
    subcategory = category.subcategories.create!(name: "Acero")
    family = subcategory.product_families.create!(name: "Chicos", unit: litre)

    assert_not category.destroy
    assert_not subcategory.destroy
    assert_includes category.errors.full_messages.to_sentence, "existen categorías"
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
      { name: "Chicos", subcategory: subcategory, unit: Catalog::Unit.create!(name: "Base", symbol: "b") }
    }
  end
  test "isolates units" do
    assert_isolated_between_organizations Catalog::Unit, attributes: { name: "Docena", symbol: "doc" }
  end

  private
    def litre
      @litre ||= Catalog::Unit.find_or_create_by!(name: "Litro") { |unit| unit.symbol = "L" }
    end
end
