require "test_helper"

class Exports::RequestTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
  end

  test "keeps the screen filter and leaves an export job for the worker" do
    filter = Records::Filter.from_params("country" => "CHINA", "hide_out_of_market" => "1")

    result = Exports.request(organization: @organization, user: users(:one), filter: filter)

    assert result.success?
    request = result.value
    assert_equal [ "queued", { "country" => "CHINA", "hide_out_of_market" => "1" }, users(:one) ],
      [ request.status, request.filter, request.requested_by ]
    assert request.file_key.present?
    job = Current.set(organization: @organization) { Ingestion::PipelineJob.sole }
    assert_equal "export", job.kind
    assert_matches_contract :export, job.payload
    assert_equal request.id, job.payload["export_request_id"]
  end

  test "an invalid filter is explained and nothing is queued" do
    filter = Records::Filter.from_params("from" => "2026-03-01", "to" => "2026-01-01")

    result = Exports.request(organization: @organization, user: users(:one), filter: filter)

    assert_equal :invalid_filter, result.error
    assert_not_empty result.details[:messages]
    Current.set(organization: @organization) do
      assert_equal 0, Exports::ExportRequest.count
      assert_equal 0, Ingestion::PipelineJob.count
    end
  end

  test "if the job cannot be queued, the request is not kept" do
    failing = ->(**) { raise ActiveRecord::RecordInvalid }

    assert_raises(ActiveRecord::RecordInvalid) do
      Current.set(organization: @organization) do
        Exports::RequestExport.new(enqueue: failing).call(user: users(:one), filter: Records::Filter.new)
      end
    end
    assert_equal 0, Current.set(organization: @organization) { Exports::ExportRequest.count }
  end
end
