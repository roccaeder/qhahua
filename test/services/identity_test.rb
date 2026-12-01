require "test_helper"

class IdentityTest < ActiveSupport::TestCase
  setup { @user = users(:one) }

  test "authenticate returns the user with the right credentials" do
    result = Identity.authenticate(email_address: @user.email_address, password: "password")

    assert result.success?
    assert_equal @user, result.value
  end

  test "authenticate accepts the email with spaces and uppercase" do
    result = Identity.authenticate(email_address: "  ONE@Example.COM ", password: "password")

    assert_equal @user, result.value
  end

  test "authenticate fails the same way for a wrong password and an unknown email" do
    wrong_password = Identity.authenticate(email_address: @user.email_address, password: "wrong")
    unknown_email = Identity.authenticate(email_address: "nobody@example.com", password: "password")

    assert_equal :invalid_credentials, wrong_password.error
    assert_equal :invalid_credentials, unknown_email.error
  end

  test "authenticate fails with blank or missing values" do
    [ [ @user.email_address, "" ], [ @user.email_address, nil ], [ "", "password" ], [ nil, "password" ] ].each do |email, password|
      result = Identity.authenticate(email_address: email, password: password)

      assert result.failure?, "#{email.inspect} / #{password.inspect} should fail"
    end
  end

  test "start_session opens a session with the request data" do
    result = nil

    assert_difference -> { @user.sessions.count }, 1 do
      result = Identity.start_session(user: @user, user_agent: "Firefox", ip_address: "10.0.0.1")
    end

    session = result.value
    assert_equal @user, session.user
    assert_equal "Firefox", session.user_agent
    assert_equal "10.0.0.1", session.ip_address
  end

  test "end_session closes the session" do
    session = Identity.start_session(user: @user, user_agent: "Firefox", ip_address: "10.0.0.1").value

    result = Identity.end_session(session)

    assert result.success?
    assert_not Session.exists?(session.id)
  end

  test "end_session without a session is not an error" do
    assert Identity.end_session(nil).success?
  end
end
