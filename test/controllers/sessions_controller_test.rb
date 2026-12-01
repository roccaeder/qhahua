require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "new shows the sign in form in Spanish" do
    get new_session_path

    assert_response :success
    assert_select "h1", I18n.t("sessions.new.title")
  end

  test "create with valid credentials signs in and goes home" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "create accepts the email with spaces and uppercase" do
    post session_path, params: { email_address: "  ONE@Example.COM ", password: "password" }

    assert_redirected_to root_path
  end

  test "create with invalid credentials does not sign in" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
  end

  test "create ignores values that are not plain strings" do
    post session_path, params: { email_address: [ @user.email_address ], password: { value: "password" } }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
  end

  test "the error message is the same for a wrong email and a wrong password" do
    post session_path, params: { email_address: "nobody@example.com", password: "password" }
    wrong_email_message = flash[:alert]

    post session_path, params: { email_address: @user.email_address, password: "wrong" }
    wrong_password_message = flash[:alert]

    assert_equal I18n.t("sessions.invalid_credentials"), wrong_email_message
    assert_equal wrong_email_message, wrong_password_message
  end

  test "the 11th attempt within 3 minutes is blocked" do
    10.times { post session_path, params: { email_address: @user.email_address, password: "wrong" } }

    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to new_session_path
    assert_equal I18n.t("sessions.rate_limited"), flash[:alert]
    assert_nil cookies[:session_id], "even the right password is rejected while blocked"
  end

  test "attempts are allowed again after 3 minutes" do
    10.times { post session_path, params: { email_address: @user.email_address, password: "wrong" } }

    travel 3.minutes + 1.second do
      post session_path, params: { email_address: @user.email_address, password: "password" }
    end

    assert_redirected_to root_path
  end

  test "destroy signs out" do
    sign_in_as(@user)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end
end
