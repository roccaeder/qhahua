require "test_helper"

class Ingestion::EnqueueJobTest < ActiveSupport::TestCase
  test "leaves the job pending for the organization and notifies the worker" do
    organization = identity_organizations(:acme)
    notified = []
    notifier = ->(job) { notified << job }

    job = Current.set(organization: organization) do
      Ingestion::EnqueueJob.new(notifier: notifier).call(kind: "export", payload: { schema_version: 1 }).value
    end

    assert_equal [ organization.id, "export", "pending", { "schema_version" => 1 } ],
      [ job.organization_id, job.kind, job.status, job.payload ]
    assert_equal [ job ], notified
  end
end
