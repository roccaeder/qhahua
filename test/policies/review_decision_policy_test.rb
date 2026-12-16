require "test_helper"

class ReviewDecisionPolicyTest < ActiveSupport::TestCase
  setup { @organization = identity_organizations(:acme) }

  %w[owner admin analyst].each do |role|
    test "#{role} sees the groups and decides" do
      policy = policy_for(role)

      assert policy.index?
      assert policy.show?
      assert policy.create?
    end
  end

  test "viewer sees the groups but cannot decide" do
    policy = policy_for("viewer")

    assert policy.index?
    assert policy.show?
    assert_not policy.create?
  end

  test "without a membership sees nothing" do
    policy = ReviewDecisionPolicy.new(nil, Review::ReviewDecision.unscoped.new)

    assert_not policy.index?
    assert_not policy.create?
  end

  private
    def policy_for(role)
      ReviewDecisionPolicy.new(Identity::Membership.new(organization: @organization, role: role), Review::ReviewDecision.unscoped.new)
    end
end
