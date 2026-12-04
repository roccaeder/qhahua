require "test_helper"

class AuthScreensTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "sign in has labels, autocomplete, show password and submitting state" do
    get new_session_path

    assert_auth_screen
    assert_select "label[for='email_address']"
    assert_select "input#email_address[autocomplete='username']"
    assert_password_field "password", "current-password"
    assert_select "input[type='submit'][data-turbo-submits-with='#{I18n.t("sessions.new.submitting")}']"
  end

  test "forgot password uses the same design" do
    get new_password_path

    assert_auth_screen
    assert_select "label[for='email_address']"
    assert_select "a[href='#{new_session_path}']", I18n.t("passwords.new.back")
  end

  test "reset password and accept invitation ask for a new password" do
    [ edit_password_path(@user.password_reset_token), edit_invitation_path(@user.generate_token_for(:invitation)) ].each do |path|
      get path

      assert_auth_screen
      assert_select "input[autocomplete='username'][readonly][value='#{@user.email_address}']"
      assert_password_field "password", "new-password"
      assert_password_field "password_confirmation", "new-password"
    end
  end

  test "errors are announced" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }
    follow_redirect!

    assert_select "[role='alert']", I18n.t("sessions.invalid_credentials")
  end

  private
    def assert_auth_screen
      assert_response :success
      assert_select "h1"
      assert_select "aside", text: /#{I18n.t("auth.panel.title")}/
      assert_select "#sidebar", count: 0
    end

    def assert_password_field(name, autocomplete)
      assert_select "label[for='#{name}']"
      assert_select "input##{name}[type='password'][autocomplete='#{autocomplete}']"
      assert_select "button[aria-controls='#{name}'][aria-pressed='false']", I18n.t("auth.show_password")
    end
end
