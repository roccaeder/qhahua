require "test_helper"

# Entrar a una empresa (/o/:slug) lleva directo a la carga de archivos.
class Identity::OrganizationsControllerTest < ActionDispatch::IntegrationTest
  test "a member enters their organization at the upload screen" do
    sign_in_as users(:one)

    get organization_path("acme")
    assert_redirected_to import_batches_path("acme")

    follow_redirect!
    assert_response :success
    assert_select "#current-organization", "Acme S.A.C."
  end

  test "a user who is not a member gets 404" do
    sign_in_as users(:one)

    get organization_path("globex")
    follow_redirect!

    assert_response :not_found
  end

  test "an organization that does not exist also gets 404" do
    sign_in_as users(:one)

    get organization_path("no-existe")
    follow_redirect!

    assert_response :not_found
  end

  test "without a session goes to the login" do
    get organization_path("acme")
    follow_redirect!

    assert_redirected_to new_session_path
  end
end
