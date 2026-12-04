require "test_helper"

class Catalog::TaxonomyForTest < ActiveSupport::TestCase
  setup do
    @acme = identity_organizations(:acme)
    Current.set(organization: @acme) do
      termos = Catalog::Category.create!(name: "Termos")
      Catalog::Category.create!(name: "Jarras")
      acero = termos.subcategories.create!(name: "Acero")
      acero.product_families.create!(name: "Chicos", comparable_unit: "unit")
    end
    Current.set(organization: identity_organizations(:globex)) { Catalog::Category.create!(name: "Ajena") }
  end

  test "returns the whole tree of that organization, ordered and loaded" do
    categories = Catalog.taxonomy_for(@acme).value

    assert_equal %w[Jarras Termos], categories.map(&:name)
    Current.set(organization: @acme) do
      assert_no_queries do
        assert_equal [ "Chicos" ], categories.last.subcategories.flat_map(&:product_families).map(&:name)
      end
    end
  end
end
