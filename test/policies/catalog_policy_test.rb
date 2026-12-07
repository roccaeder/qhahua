require "test_helper"

class CatalogPolicyTest < ActiveSupport::TestCase
  POLICIES = {
    CategoryPolicy => Catalog::Category,
    SubcategoryPolicy => Catalog::Subcategory,
    ProductFamilyPolicy => Catalog::ProductFamily,
    UnitPolicy => Catalog::Unit,
    MaterialPolicy => Catalog::Material,
    BrandPolicy => Catalog::Brand,
    ClassificationRulePolicy => Catalog::ClassificationRule
  }.freeze

  setup { @organization = identity_organizations(:acme) }

  { "owner" => true, "admin" => true, "analyst" => false, "viewer" => false }.each do |role, allowed|
    test "#{role} #{allowed ? "manages" : "cannot manage"} the catalog" do
      membership = Identity::Membership.new(organization: @organization, role: role)

      POLICIES.each do |policy_class, model|
        policy = policy_class.new(membership, model.unscoped.new(organization: @organization))

        %i[index? create? update? destroy?].each do |query|
          assert_equal allowed, policy.public_send(query), "#{policy_class}##{query}"
        end
      end
    end
  end

  test "an owner cannot manage another organization's catalog" do
    membership = Identity::Membership.new(organization: @organization, role: "owner")
    record = Catalog::Category.unscoped.new(organization: identity_organizations(:globex))

    assert_not CategoryPolicy.new(membership, record).update?
  end

  test "someone without membership can do nothing" do
    assert_not CategoryPolicy.new(nil, Catalog::Category).index?
  end
end
