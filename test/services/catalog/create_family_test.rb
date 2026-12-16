require "test_helper"

class Catalog::CreateFamilyTest < ActiveSupport::TestCase
  setup do
    @acme = identity_organizations(:acme)
    @parent, @unit = Current.set(organization: @acme) do
      [ Catalog::Category.create!(name: "Salud").subcategories.create!(name: "Ortodoncia"),
        Catalog::Unit.create!(name: "Unidad", symbol: "u") ]
    end
  end

  test "creates the family and returns its id" do
    result = Catalog.create_family(organization: @acme, parent_id: @parent.id, name: "Alineadores", unit_id: @unit.id)

    assert result.success?
    Current.set(organization: @acme) do
      family = Catalog::ProductFamily.find(result.value)
      assert_equal [ "Alineadores", @parent, @unit ], [ family.name, family.subcategory, family.unit ]
    end
  end

  test "a repeated name or a missing unit is explained" do
    Catalog.create_family(organization: @acme, parent_id: @parent.id, name: "Alineadores", unit_id: @unit.id)

    repeated = Catalog.create_family(organization: @acme, parent_id: @parent.id, name: "alineadores", unit_id: @unit.id)
    no_unit = Catalog.create_family(organization: @acme, parent_id: @parent.id, name: "Brackets", unit_id: nil)

    assert_equal [ :invalid_family, :invalid_family ], [ repeated.error, no_unit.error ]
    assert_not_empty repeated.details[:messages]
    assert_not_empty no_unit.details[:messages]
  end

  test "a subcategory of another organization cannot be used" do
    result = Catalog.create_family(organization: identity_organizations(:globex), parent_id: @parent.id,
      name: "Alineadores", unit_id: @unit.id)

    assert result.failure?
    assert_equal 0, Catalog::ProductFamily.unscoped.where(name: "Alineadores").count
  end

  test "the form options list only that organization's subcategories and units" do
    Current.set(organization: identity_organizations(:globex)) do
      Catalog::Category.create!(name: "Ajena").subcategories.create!(name: "Otra")
      Catalog::Unit.create!(name: "Ajena", symbol: "a")
    end

    options = Catalog.family_form_options(@acme).value

    assert_equal({ @parent.id => "Salud › Ortodoncia" }, options.parents)
    assert_equal({ @unit.id => "Unidad (u)" }, options.units)
  end
end
