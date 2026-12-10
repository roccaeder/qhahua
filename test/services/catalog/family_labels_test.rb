require "test_helper"

class Catalog::FamilyLabelsTest < ActiveSupport::TestCase
  setup do
    @acme = identity_organizations(:acme)
    @litro = Current.set(organization: @acme) { Catalog::Unit.create!(name: "Litro", symbol: "L") }
  end

  test "names every family with its category and subcategory, ordered" do
    termo, jarra = Current.set(organization: @acme) do
      [ family("Termos", "Acero", "Chicos"), family("Jarras", "Vidrio", "Grandes") ]
    end

    labels = Catalog.family_labels(@acme).value

    assert_equal({ jarra.id => "Jarras › Vidrio › Grandes", termo.id => "Termos › Acero › Chicos" }, labels)
  end

  test "only the families of that organization, in three queries" do
    Current.set(organization: @acme) { family("Termos", "Acero", "Chicos") }
    Current.set(organization: identity_organizations(:globex)) do
      Catalog::Category.create!(name: "Ajena").subcategories.create!(name: "Otra")
        .product_families.create!(name: "Ajena", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end

    labels = nil
    assert_queries_count(3) { labels = Catalog.family_labels(@acme).value }

    assert_equal [ "Termos › Acero › Chicos" ], labels.values
  end

  private
    def family(category, subcategory, name)
      Catalog::Category.create!(name: category).subcategories.create!(name: subcategory).product_families.create!(name: name, unit: @litro)
    end
end
