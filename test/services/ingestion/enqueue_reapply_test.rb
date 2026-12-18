require "test_helper"

class Ingestion::EnqueueReapplyTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { @organization = identity_organizations(:acme) }

  test "saves a reapply job for the organization and notifies the worker" do
    notified = []

    job = Current.set(organization: @organization) do
      Ingestion::EnqueueReapply.new(notifier: ->(created) { notified << created }).call.value
    end

    assert_equal [ "reapply", "pending", @organization.id ], [ job.kind, job.status, job.organization_id ]
    assert_equal({ "schema_version" => 1, "organization_id" => @organization.id }, job.payload)
    assert_equal [ job ], notified
  end

  test "a reapply already waiting is not duplicated" do
    first = Ingestion.reapply(organization: @organization).value
    second = Ingestion.reapply(organization: @organization).value

    assert_equal first, second
    assert_equal 1, Ingestion::PipelineJob.unscoped.where(kind: "reapply").count
  end

  test "a reapply already running does not stop a new one" do
    Ingestion.reapply(organization: @organization).value.update!(status: "running")

    Ingestion.reapply(organization: @organization)

    assert_equal %w[pending running], Ingestion::PipelineJob.unscoped.where(kind: "reapply").order(:status).pluck(:status)
  end

  test "a review decision enqueues the reapply job" do
    assert_enqueued_with(job: Ingestion::ReapplyJob, args: [ @organization.id ]) do
      EventBus.publish("review.decided", organization_id: @organization.id, review_decision_id: 1)
    end
  end

  test "a reverted decision enqueues the reapply job" do
    assert_enqueued_with(job: Ingestion::ReapplyJob, args: [ @organization.id ]) do
      EventBus.publish("review.reverted", organization_id: @organization.id, review_decision_id: 1)
    end
  end

  test "a rule added from the review enqueues the reapply job" do
    assert_enqueued_with(job: Ingestion::ReapplyJob, args: [ @organization.id ]) do
      EventBus.publish("catalog.rule_added", organization_id: @organization.id, rule_id: 1)
    end
  end

  test "the job asks the worker to reapply" do
    Ingestion::ReapplyJob.perform_now(@organization.id)

    assert Ingestion::PipelineJob.unscoped.exists?(kind: "reapply", organization: @organization)
  end
end
