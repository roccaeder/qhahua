require "test_helper"

class OrganizationPolicyTest < ActiveSupport::TestCase
  # rol => acciones permitidas (matriz D7)
  ALLOWED = {
    owner:   %i[show? update? destroy?],
    admin:   %i[show? update?],
    analyst: %i[show?],
    viewer:  %i[show?]
  }.freeze

  setup { @organization = identity_organizations(:acme) }

  ALLOWED.each do |role, allowed|
    %i[show? update? destroy?].each do |action|
      expected = allowed.include?(action)

      test "#{role} #{expected ? 'can' : 'cannot'} #{action}" do
        membership = Identity::Membership.new(user: users(:one), organization: @organization, role: role)

        assert_equal expected, OrganizationPolicy.new(membership, @organization).public_send(action)
      end
    end
  end

  test "a member cannot act on another organization" do
    owner = Identity::Membership.new(user: users(:one), organization: @organization, role: :owner)

    policy = OrganizationPolicy.new(owner, identity_organizations(:globex))

    assert_not policy.show?
    assert_not policy.destroy?
  end

  test "without a membership everything is denied" do
    policy = OrganizationPolicy.new(nil, @organization)

    assert_not policy.show?
  end

  test "the base policy denies everything" do
    owner = Identity::Membership.new(user: users(:one), organization: @organization, role: :owner)

    %i[index? show? create? update? destroy?].each do |action|
      assert_not ApplicationPolicy.new(owner).public_send(action), action
    end
  end
end
