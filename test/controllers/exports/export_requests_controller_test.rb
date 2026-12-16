require "test_helper"

class Exports::ExportRequestsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @organization = identity_organizations(:acme)
  end

  test "asking for the Excel shows at once that it is being prepared, with the screen filter" do
    sign_in_as users(:one)

    post exports_path("acme"), params: { country: "CHINA" }, as: :turbo_stream

    assert_response :success
    assert_select "turbo-stream[action='replace'][target='export-status']" do
      assert_select "template p", I18n.t("exports.status.preparing")
      assert_select "template [data-controller='progress'][data-progress-active-value='true']"
    end
    assert_equal({ "country" => "CHINA" }, Current.set(organization: @organization) { Exports::ExportRequest.sole.filter })
  end

  test "an invalid filter is explained" do
    sign_in_as users(:one)

    post exports_path("acme"), params: { from: "2026-03-01", to: "2026-01-01" }, as: :turbo_stream

    assert_select "template .alert-bad", /Revisa los filtros/
  end

  test "the progress shows the link with the row count when it is ready, and stops polling" do
    request = export_request(status: "completed", row_count: 1200, completed_at: 1.hour.ago)
    sign_in_as users(:one)

    get export_path("acme", request), as: :turbo_stream

    assert_select "template a[href='#{download_export_path("acme", request)}']", "Descargar registros.xlsx · 1200 filas"
    assert_select "template [data-controller='progress']", count: 0
  end

  test "a failed export says so in words for people" do
    request = export_request(status: "failed")
    sign_in_as users(:one)

    get export_path("acme", request), as: :turbo_stream

    assert_select "template .alert-bad", I18n.t("exports.status.failed")
  end

  test "downloading redirects to a short-lived signed URL of the file" do
    request = export_request(status: "completed", row_count: 3, completed_at: 1.hour.ago)
    sign_in_as users(:one)

    get download_export_path("acme", request)

    assert_response :redirect
    assert_match %r{/rails/active_storage/disk/.+/registros\.xlsx}, response.location
  end

  test "after 24 hours the link has expired" do
    request = export_request(status: "completed", row_count: 3, completed_at: 25.hours.ago)
    sign_in_as users(:one)

    get download_export_path("acme", request)

    assert_redirected_to records_path("acme")
    assert_equal I18n.t("exports.status.expired"), flash[:alert]
  end

  test "a viewer can download too" do
    Identity::Membership.create!(user: users(:two), organization: @organization, role: "viewer")
    sign_in_as users(:two)

    post exports_path("acme"), as: :turbo_stream

    assert_response :success
  end

  test "another organization's export is not reachable" do
    request = export_request(status: "completed", row_count: 3, completed_at: 1.hour.ago)
    sign_in_as users(:two) # miembro de globex

    get download_export_path("globex", request)

    assert_response :not_found
  end

  private
    def export_request(**attributes)
      Current.set(organization: @organization) do
        Exports::ExportRequest.create!(requested_by: users(:one), file_key: SecureRandom.hex, **attributes)
      end
    end
end
