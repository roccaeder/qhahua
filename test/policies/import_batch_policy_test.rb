require "test_helper"

class ImportBatchPolicyTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    @batch = Ingestion::ImportBatch.unscoped.new(organization: @organization)
  end

  { "owner" => true, "admin" => true, "analyst" => true, "viewer" => false }.each do |role, can_upload|
    test "#{role} sees batches and #{can_upload ? "can" : "cannot"} upload" do
      policy = ImportBatchPolicy.new(Identity::Membership.new(organization: @organization, role: role), @batch)

      assert policy.index?
      assert policy.show?
      assert_equal can_upload, policy.create?
      assert_equal can_upload, policy.confirm_header?
      assert_equal can_upload, policy.retry?
    end
  end

  test "no one acts on another organization's batch" do
    membership = Identity::Membership.new(organization: @organization, role: "owner")
    other = Ingestion::ImportBatch.unscoped.new(organization: identity_organizations(:globex))
    policy = ImportBatchPolicy.new(membership, other)

    assert_not policy.show?
    assert_not policy.create?
    assert_not policy.confirm_header?
    assert_not policy.retry?
  end

  test "someone without membership can do nothing" do
    policy = ImportBatchPolicy.new(nil, @batch)

    assert_not policy.index?
    assert_not policy.create?
  end
end
