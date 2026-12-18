require "test_helper"

class ReviewDecisionPolicyTest < ActiveSupport::TestCase
  setup { @organization = identity_organizations(:acme) }

  %w[owner admin analyst].each do |role|
    test "#{role} sees the groups and decides" do
      policy = policy_for(role)

      assert policy.index?
      assert policy.show?
      assert policy.create?
      assert policy_for(role, decision_in: @organization).revert?
    end
  end

  test "viewer sees the groups but cannot decide" do
    policy = policy_for("viewer")

    assert policy.index?
    assert policy.show?
    assert_not policy.create?
    assert_not policy_for("viewer", decision_in: @organization).revert?
  end

  test "a decision of another organization cannot be reverted" do
    assert_not policy_for("owner", decision_in: identity_organizations(:globex)).revert?
  end

  test "without a membership sees nothing" do
    policy = ReviewDecisionPolicy.new(nil, Review::ReviewDecision.unscoped.new)

    assert_not policy.index?
    assert_not policy.create?
  end

  private
    def policy_for(role, decision_in: nil)
      ReviewDecisionPolicy.new(Identity::Membership.new(organization: @organization, role: role),
        Review::ReviewDecision.unscoped.new(organization: decision_in))
    end
end
