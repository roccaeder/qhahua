require "test_helper"

class RecordPolicyTest < ActiveSupport::TestCase
  setup { @organization = identity_organizations(:acme) }

  %w[owner admin analyst viewer].each do |role|
    test "#{role} sees the records but cannot change them" do
      policy = RecordPolicy.new(Identity::Membership.new(organization: @organization, role: role), Records::Record.unscoped.new)

      assert policy.index?
      assert_not policy.create?
      assert_not policy.update?
      assert_not policy.destroy?
    end
  end

  test "without a membership sees nothing" do
    assert_not RecordPolicy.new(nil, Records::Record.unscoped.new).index?
  end
end
