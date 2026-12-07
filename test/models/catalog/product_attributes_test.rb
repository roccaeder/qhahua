require "test_helper"

class Catalog::ProductAttributesTest < ActiveSupport::TestCase
  setup { Current.organization = identity_organizations(:acme) }

  test "a brand does not repeat, ignoring case and extra spaces" do
    Catalog::Brand.create!(name: "Kallpa")

    [ "KALLPA", " kallpa " ].each { |name| assert_not Catalog::Brand.new(name: name).valid?, name }
  end

  test "a material does not repeat, ignoring case" do
    Catalog::Material.create!(name: "Vidrio")

    assert_not Catalog::Material.new(name: "VIDRIO").valid?
  end

  test "another organization can use the same brand" do
    Catalog::Brand.create!(name: "Kallpa")

    Current.set(organization: identity_organizations(:globex)) do
      assert Catalog::Brand.new(name: "Kallpa").valid?
    end
  end

  test "isolates materials" do
    assert_isolated_between_organizations Catalog::Material, attributes: { name: "Vidrio" }
  end

  test "isolates brands" do
    assert_isolated_between_organizations Catalog::Brand, attributes: { name: "Kallpa" }
  end
end
