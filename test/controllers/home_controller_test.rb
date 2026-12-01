require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "requires a signed in user" do
    get root_path

    assert_redirected_to new_session_path
  end

  test "after signing in, returns to the page that was requested" do
    get root_path
    post session_path, params: { email_address: users(:one).email_address, password: "password" }

    assert_redirected_to root_url
  end

  test "shows the signed in user and the sign out button" do
    sign_in_as(users(:one))

    get root_path

    assert_response :success
    assert_select "h1", I18n.t("home.show.greeting", email: users(:one).email_address)
    assert_select "form[action='#{session_path}'] button", I18n.t("layouts.application.sign_out")
  end
end
