require "test_helper"

class ExportRequestPolicyTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
  end

  %w[owner admin analyst viewer].each do |role|
    test "#{role} requests and downloads a finished file" do
      policy = ExportRequestPolicy.new(Identity::Membership.new(organization: @organization, role: role), request)

      assert policy.create?
      assert policy.show?
      assert policy.download?
    end
  end

  test "an expired or unfinished file is not downloaded" do
    membership = Identity::Membership.new(organization: @organization, role: "owner")

    assert_not ExportRequestPolicy.new(membership, request(completed_at: 25.hours.ago)).download?
    assert_not ExportRequestPolicy.new(membership, request(status: "processing", completed_at: nil)).download?
  end

  test "no one sees another organization's request, and without membership nothing" do
    membership = Identity::Membership.new(organization: @organization, role: "owner")
    other = request(organization: identity_organizations(:globex))

    assert_not ExportRequestPolicy.new(membership, other).show?
    assert_not ExportRequestPolicy.new(membership, other).download?
    assert_not ExportRequestPolicy.new(nil, request).create?
  end

  private
    def request(organization: @organization, status: "completed", completed_at: 1.hour.ago)
      Exports::ExportRequest.unscoped.new(organization: organization, status: status, completed_at: completed_at)
    end
end
