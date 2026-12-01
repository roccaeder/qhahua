require "test_helper"

class PasswordsMailerTest < ActionMailer::TestCase
  test "reset is in Spanish and includes a link to change the password" do
    user = users(:one)

    mail = PasswordsMailer.reset(user)

    assert_equal [ user.email_address ], mail.to
    assert_equal I18n.t("passwords_mailer.reset.subject"), mail.subject
    assert_match %r{/passwords/[^/\s]+/edit}, mail.text_part.body.to_s
    assert_match "15 minutos", mail.text_part.body.to_s
  end
end
