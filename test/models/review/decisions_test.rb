require "test_helper"

class Review::DecisionsTest < ActiveSupport::TestCase
  test "the memory isolates organizations" do
    assert_isolated_between_organizations Review::DescriptionDecision, attributes: -> {
      { description: "ALINEADOR DENTAL, KIT", product_family_id: new_family.id, decided_by: users(:one) }
    }
  end

  test "the history isolates organizations" do
    assert_isolated_between_organizations Review::ReviewDecision, attributes: -> {
      { user: users(:one), description_group: "alineador", product_family_id: new_family.id,
        descriptions_count: 1, rows_count: 3 }
    }
  end

  test "a description is remembered once per organization" do
    Current.set(organization: identity_organizations(:acme)) do
      family = new_family
      Review::DescriptionDecision.create!(description: "CAJA", product_family_id: family.id, decided_by: users(:one))

      assert_raises(ActiveRecord::RecordNotUnique) do
        Review::DescriptionDecision.create!(description: "CAJA", product_family_id: family.id, decided_by: users(:one))
      end
    end
  end

  test "the import items seen by the review are read only" do
    Current.set(organization: identity_organizations(:acme)) do
      assert Review::ImportItem.new.readonly?
    end
  end

  private
    def new_family
      Catalog::Category.create!(name: "Salud").subcategories.create!(name: "Ortodoncia")
        .product_families.create!(name: "Alineadores", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end
end
