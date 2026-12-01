require "test_helper"

class Identity::OrganizationTest < ActiveSupport::TestCase
  test "builds the slug from the name" do
    organization = Identity::Organization.create!(name: "Acme Perú S.A.C.")

    assert_equal "acme-peru-sac", organization.slug
  end

  test "keeps a slug that was written by hand" do
    organization = Identity::Organization.create!(name: "Nueva", slug: "mi-empresa")

    assert_equal "mi-empresa", organization.slug
  end

  test "requires a name" do
    assert_not Identity::Organization.new(name: "").valid?
  end

  test "the slug must be unique" do
    organization = Identity::Organization.new(name: "Otra", slug: identity_organizations(:acme).slug)

    assert_not organization.valid?
    assert organization.errors.of_kind?(:slug, :taken)
  end

  test "the slug must be valid for a URL" do
    [ "Con Espacios", "con_guion_bajo", "-empieza", "termina-", "ñandú" ].each do |slug|
      assert_not Identity::Organization.new(name: "X", slug: slug).valid?, "#{slug.inspect} should be invalid"
    end
  end

  test "uses the slug in URLs" do
    assert_equal "acme", identity_organizations(:acme).to_param
  end
end
