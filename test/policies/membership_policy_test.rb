require "test_helper"

class MembershipPolicyTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    @globex = identity_organizations(:globex)
  end

  %i[owner admin].each do |role|
    test "#{role} can list and manage analysts and viewers" do
      policy = policy_for(role, target(:analyst))

      assert policy.index?
      assert policy.create?
      assert policy.update?
      assert policy.destroy?
    end
  end

  %i[analyst viewer].each do |role|
    test "#{role} cannot manage members" do
      policy = policy_for(role, target(:viewer))

      assert_not policy.index?
      assert_not policy.create?
      assert_not policy.update?
      assert_not policy.destroy?
    end
  end

  test "an owner can manage other owners" do
    policy = policy_for(:owner, target(:owner))

    assert policy.update?
    assert policy.destroy?
  end

  test "an admin cannot touch an owner" do
    policy = policy_for(:admin, target(:owner))

    assert_not policy.update?
    assert_not policy.destroy?
  end

  test "an admin cannot give the owner role" do
    invited = target(:viewer)
    assert policy_for(:admin, invited).update?

    invited.role = :owner

    assert_not policy_for(:admin, invited).update?
    assert_not policy_for(:admin, target(:owner)).create?
  end

  test "an admin cannot demote an owner" do
    owner = Identity::Membership.create!(user: users(:two), organization: @organization, role: :owner)
    owner.role = :viewer

    assert_not policy_for(:admin, owner).update?
  end

  test "nobody manages members of another organization" do
    foreign = Identity::Membership.new(user: users(:two), organization: @globex, role: :viewer)

    assert_not policy_for(:owner, foreign).update?
    assert_not policy_for(:owner, foreign).destroy?
  end

  test "without a membership everything is denied" do
    assert_not MembershipPolicy.new(nil, target(:viewer)).index?
  end

  private
    def policy_for(role, record)
      membership = Identity::Membership.new(user: users(:one), organization: @organization, role: role)
      MembershipPolicy.new(membership, record)
    end

    def target(role)
      Identity::Membership.new(user: users(:two), organization: @organization, role: role)
    end
end
