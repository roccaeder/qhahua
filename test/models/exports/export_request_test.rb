require "test_helper"

class Exports::ExportRequestTest < ActiveSupport::TestCase
  test "the requests isolate organizations" do
    assert_isolated_between_organizations Exports::ExportRequest, attributes: -> {
      { requested_by: users(:one), file_key: SecureRandom.hex }
    }
  end

  test "a finished file can be downloaded for 24 hours" do
    request = Exports::ExportRequest.unscoped.new(status: "completed", completed_at: Time.zone.parse("2026-12-16 10:00"))

    assert request.downloadable?(now: Time.zone.parse("2026-12-17 09:59"))
    assert request.expired?(now: Time.zone.parse("2026-12-17 10:01"))
    assert_not request.downloadable?(now: Time.zone.parse("2026-12-17 10:01"))
  end

  test "only a completed request is downloadable" do
    %w[queued processing failed].each do |status|
      request = Exports::ExportRequest.unscoped.new(status: status)

      assert_not request.downloadable?, status
      assert_not request.expired?, status
    end
    assert Exports::ExportRequest.unscoped.new(status: "queued").in_progress?
  end
end
