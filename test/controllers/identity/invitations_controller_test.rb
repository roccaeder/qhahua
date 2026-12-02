require "test_helper"

class Identity::InvitationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @token = @user.generate_token_for(:invitation)
  end

  test "the invited person sets the password and can sign in" do
    get edit_invitation_path(@token)
    assert_response :success

    patch invitation_path(@token), params: { password: "nueva-clave", password_confirmation: "nueva-clave" }

    assert_redirected_to new_session_path
    assert User.authenticate_by(email_address: @user.email_address, password: "nueva-clave")
  end

  test "the link works only once" do
    patch invitation_path(@token), params: { password: "nueva-clave", password_confirmation: "nueva-clave" }

    get edit_invitation_path(@token)

    assert_redirected_to new_session_path
    assert_equal I18n.t("identity.invitations.invalid_token"), flash[:alert]
  end

  test "the link expires after 7 days" do
    travel 7.days + 1.minute do
      get edit_invitation_path(@token)
    end

    assert_redirected_to new_session_path
  end

  test "an empty or mismatched password is rejected" do
    [ [ "", "" ], [ "una-clave", "otra-clave" ] ].each do |password, confirmation|
      patch invitation_path(@token), params: { password: password, password_confirmation: confirmation }

      assert_redirected_to edit_invitation_path(@token)
    end
    assert User.authenticate_by(email_address: @user.email_address, password: "password")
  end
end
