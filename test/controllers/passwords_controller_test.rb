require "test_helper"

class PasswordsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "new" do
    get new_password_path

    assert_response :success
    assert_select "h1", I18n.t("passwords.new.title")
  end

  test "create sends the reset email" do
    post passwords_path, params: { email_address: @user.email_address }

    assert_enqueued_email_with PasswordsMailer, :reset, args: [ @user ]
    assert_redirected_to new_session_path
    follow_redirect!
    assert_notice I18n.t("passwords.instructions_sent")
  end

  test "create for an unknown email shows the same message but sends no mail" do
    post passwords_path, params: { email_address: "missing-user@example.com" }

    assert_enqueued_emails 0
    assert_redirected_to new_session_path
    follow_redirect!
    assert_notice I18n.t("passwords.instructions_sent")
  end

  test "edit" do
    get edit_password_path(@user.password_reset_token)

    assert_response :success
  end

  test "edit with an invalid token" do
    get edit_password_path("invalid token")

    assert_redirected_to new_password_path
    follow_redirect!
    assert_alert I18n.t("passwords.invalid_token")
  end

  test "the reset link expires" do
    token = @user.password_reset_token

    travel @user.password_reset_token_expires_in + 1.second do
      get edit_password_path(token)
    end

    assert_redirected_to new_password_path
  end

  test "update changes the password and closes other sessions" do
    @user.sessions.create!

    assert_changes -> { @user.reload.password_digest } do
      put password_path(@user.password_reset_token), params: { password: "new", password_confirmation: "new" }
    end

    assert_redirected_to new_session_path
    assert_empty @user.sessions
    follow_redirect!
    assert_notice I18n.t("passwords.updated")
  end

  test "update with non matching passwords" do
    token = @user.password_reset_token

    assert_no_changes -> { @user.reload.password_digest } do
      put password_path(token), params: { password: "no", password_confirmation: "match" }
    end

    assert_redirected_to edit_password_path(token)
    follow_redirect!
    assert_alert I18n.t("passwords.mismatch")
  end

  private
    def assert_notice(text)
      assert_select "#notice", text
    end

    def assert_alert(text)
      assert_select "#alert", text
    end
end
