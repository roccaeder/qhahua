require "test_helper"

class Identity::OrganizationsControllerTest < ActionDispatch::IntegrationTest
  test "a member enters their organization and sees their role" do
    sign_in_as users(:one)

    get organization_path("acme")

    assert_response :success
    assert_select "h1", "Acme S.A.C."
    assert_match I18n.t("identity.roles.owner"), response.body
  end

  test "a user who is not a member gets 404" do
    sign_in_as users(:one)

    get organization_path("globex")

    assert_response :not_found
  end

  test "an organization that does not exist also gets 404" do
    sign_in_as users(:one)

    get organization_path("no-existe")

    assert_response :not_found
  end

  test "without a session goes to the login" do
    get organization_path("acme")

    assert_redirected_to new_session_path
  end
end
