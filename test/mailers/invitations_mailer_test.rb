require "test_helper"

class InvitationsMailerTest < ActionMailer::TestCase
  setup { @membership = identity_memberships(:one_acme) }

  test "a new person gets a link to set the password" do
    mail = InvitationsMailer.invite(@membership, new_user: true)

    assert_equal [ users(:one).email_address ], mail.to
    assert_includes mail.subject, "Acme"
    assert_match %r{/invitations/.+/edit}, mail.text_part.body.to_s
  end

  test "a person with an account gets the sign in and forgot password links" do
    body = InvitationsMailer.invite(@membership, new_user: false).text_part.body.to_s

    assert_match %r{/session/new}, body
    assert_match %r{/passwords/new}, body
    assert_no_match %r{/invitations/}, body
  end

  test "the HTML version carries the brand and the same link" do
    body = InvitationsMailer.invite(@membership, new_user: true).html_part.body.to_s

    assert_includes body, "Qhahua"
    assert_match %r{href="[^"]+/invitations/[^"]+/edit"}, body
  end
end
